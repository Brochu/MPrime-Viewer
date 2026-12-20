# Metroid Prime project notes

A D3D12 project built on Metroid Prime Remastered's data, with two parts. The scope is still moving as we learn what the data contains.

- **Room viewer:** shows the game's rooms and compares their baked lighting with hardware ray tracing.
- **Effects:** parses the particle effects and compiles them into GPU compute shaders. This may be a separate exe, or run inside the rooms.

## Viewer steps

1. **Model on screen**, loaded from the converted glTF + PNG files. Opaque only.
2. **Model browser** for all converted models.
3. **Preprocessor** that turns the raw assets into our own binary format, replacing the glTF loader.
4. **Full room**, built by the viewer from an instance list, with GPU culling.
5. **Baked lighting**, from the game's lightmaps and probes.
6. **Ray tracing** and the side-by-side comparison.

### Viewer design

- The renderer only sees plain arrays (vertices, indices, parts, materials, instances). The loader fills them, so replacing glTF doesn't touch the renderer.
- The glTF loader stays basic. Anything missing from glTF (mipmaps, layered materials, skeletons, room placement) waits for the preprocessor.
- Everything is drawn from an instance array, even a single model. Dynamic objects use the same array.
- Bindless: every texture has a permanent heap slot, and materials store indices. Slot 0 is a pink "missing" texture.
- Draws are grouped by pipeline (opaque, alpha-tested, transparent), not by material.
- Culling is per instance, then per meshlet.

### Preprocessor

Starts from the raw assets in `data/extracted/paks/`, never from the converted ones, so nothing is lost in between. It resolves every GUID to an index and keeps a GUID table on the side for debugging. Rooms are never merged into one mesh.

| Output | Contents |
|---|---|
| Vertices | One set per model, with positions in their own array |
| Indices | Full triangle list, for ray tracing |
| Parts | One per material: its range in the indices and in the meshlets |
| Meshlets | Built per part with meshoptimizer, with bounds for culling |
| Materials | Texture indices, constants, pipeline |
| Textures | With mipmaps. ASTC becomes BC7, since desktop GPUs can't read ASTC |
| Rooms | Instances: transform, model index, flags, lightmap entry |

Each part is one BLAS geometry, so a ray hit finds its material with `parts[InstanceID() + GeometryIndex()]`.

### Lighting comparison

| Mode | Lighting |
|---|---|
| Baked | Lightmaps and probes |
| Partial RT | Baked, plus ray-traced reflections and dynamic light shadows |
| Full RT | Direct, bounced and emissive light, denoised |
| Reference | Full RT accumulated over time, without a denoiser |

Shown with a split-screen slider, a difference view and GPU timings. Partial RT must not add the static lights again, because the lightmaps probably include them already.

## Effects

Properties such as size, color and velocity are expression trees built from about 50 node types.

1. Parse the effect files.
2. A CPU interpreter evaluates the trees and acts as the reference.
3. A compiler generates HLSL from the same trees.
4. Tests check that the CPU and GPU agree, using the same per-particle random numbers.
5. Scale to thousands of simultaneous effects and measure the cost.

| Data | Raw files | In `gundata` |
|---|---|---|
| Particle systems (`GENP`, `gpsm` in `gundata`) | 1,434 | 317, 100 of which spawn child systems on a timeline (`KSSM`) |
| Swooshes (`SWSH`): trails and ribbons | 59 | 18 |
| Electric arcs (`ELSM`, `ELC2`) | 36 | 2 |
| Projectiles (`WPSM`) | 53 | 14 |
| Impact responses (`CRSM`): surface to effect, decal and sound | 46 | 14 |
| Decals (`DPSM`) | 33 | 8 |

- **Raw files** are in `paks/`. They use the same node names as `gundata`, with the letters reversed (`TSNC` is `CNST`). No existing tool here parses them.
- **`gundata`** is a separate local extract of Samus's weapon effects as YAML, with their textures and models. Use it to check the raw parser.
- **Rooms:** 276 of 326 place effects through `EffectMP1` components, 3,929 in total, so they could be simulated in the viewer.

Four-letter keys hold values or nested nodes:

```yaml
MAXP: {CNST: 0x00000018}      # maximum particles
WIDT:
  IRND:                       # random value in a range
    a: {CNST: 1}
    b: {CNST: 3}
KSSM:
  spawns:
  - startFrame: 0x00000013
    systems:
    - {id: MP1/SamGunFx/PART_E00F7F95.gpsm.yaml, ...}
```

- Most frequent nodes: `CNST`, `RAND`, `KEYP`, `KEYE`, `SETR`, `IRND`, `ANGC`, `RLPT`, `RTOV`, `LFTW`, `SCAL`, `FADE`, `WIND`, `GRAV`, `MULT`, `PULS`, `SEMR`, `CIRC`, `SWRL`, `IMPL`, `LMPL`.
- `LTYP = 1` looks like a dynamic light and `ATEX` like an animated texture atlas. Confirm both.
- The largest constant `MAXP` in `gundata` is 401, so a stress test needs many effects at once.

### Order of effects

| Step | Effect | Child systems | What it adds |
|---|---|---|---|
| 1 | `BombExplo` | 9 | Sprites and timed spawning, with no models or trails |
| 2 | `SuperMissile` | 17 | Trails, 2 models, a decal |
| 3 | `Wave2nd_1` | 1 | Lightning |
| 4 | `IceBall` | 41 | The hardest: 7 models, 12 textures |

All four are in `paks/Preload/MPR1/SamGunFxMP1/`.

### Questions worth measuring

- Generated HLSL versus a GPU bytecode interpreter: which is faster, and what do extra pipeline states cost?
- **Work graphs versus `ExecuteIndirect`** for child system spawning.
- How does the cost scale with thousands of effects?

## Data

Everything is in `data/extracted/`. The [README](README.md) explains how to extract the preprocessor's input from the game:

| Path | Contents |
|---|---|
| `paks/` | Raw assets, one folder per PAK. `retrotool` adds a footer to each file with its GUID and names, since some filenames have no GUID |
| `MaterialArchive.arc` | The game's material archive, probably compiled shaders. Not parsed yet |

The other files are local conversions for the first viewer steps. The README doesn't cover them, and the preprocessor never reads them:

| Path | Contents |
|---|---|
| `assets.tsv` | List of the raw assets |
| `converted/CMDL`, `SMDL`, `WMDL` | 10,643 models as `<id>/out.gltf` (static, skinned, world) |
| `converted/PNG` | Textures used by those models, shared |
| `converted/TXTR` | All 6,973 textures as DDS. Use these for HDR skies, which are clipped in PNG |
| `converted/CSMP`, `MSBT` | Audio as WAV, text as JSON |

The source of [retrotool](https://github.com/PrimeDecomp/retrotool) is the format reference. It reads models and textures, and parts of `ROOM` and `MCON` (model placement).

**Lighting in the raw rooms**

- 280 of 326 rooms have a 4-layer HDR lightmap and a probe file (`LTPB`). Each lightmap has one atlas entry per object.
- There are 14,216 static lights (up to 369 in one room) and 136 dynamic ones.
- `LightStatic` fields: colour `0x8b76d48e`, type `0x52d4c579`, probably intensity `0xdd21d666` and cone angle `0x664b1a7c`.
- A light's position is in a separate `Entity` component. For 45% of static lights, the entity's ID is the light's ID XOR `9e6d33925559860d9006b5746640b9db` (raw byte order).

## Still unknown

- Positions of the other 55% of static lights. They seem to follow the same order as their entities, but not one to one.
- Light types and units, the atlas entry layout, and the meaning of lightmap layers 1-3.
- Whether the converted models include lightmap UVs.
- `CHPR` (probably skeletons and animations): no converter yet.
- Whether effects run inside the room viewer, in their own exe, or both.

## Working with agents

- **Start without a window.** The effect parser and interpreter should run from the command line, so agents can check their own work.
- **Write a one-page spec per node type** with inputs, formula and expected values. The file names don't explain exact behavior, and agents will guess convincingly.
- **Use a random generator keyed by particle and property.** A sequential generator gives different results once particles run in parallel.
- **Check against the original** by comparing with footage or an emulator. Two implementations can agree and both be wrong.
