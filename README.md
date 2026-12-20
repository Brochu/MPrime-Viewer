# MPrime-Viewer
Metroid Prime viewer

## Getting the game data

This repo contains no game data. You extract it from your own copy of Metroid Prime Remastered, which takes a few minutes. Run every command in PowerShell, from the root of this repo.

You need:

- The base game (version 1.0.0) as an `.nsp` file, placed in `data\`. Keep only one `.nsp` there.
- The keys dumped from your Switch, placed at `keys\prod.keys`.
- About 21 GB of free disk space, 14 GB of which is freed at the end.

### 1. Install the tools

- **nstool**: download [v1.9.2](https://github.com/jakcron/nstool/releases/tag/v1.9.2) and put `nstool.exe` in a folder on your `PATH`.
- **retrotool**: it has no prebuilt version, so install [Rust](https://rustup.rs), then build it with our patch:

```powershell
git clone https://github.com/PrimeDecomp/retrotool ..\retrotool
git -C ..\retrotool checkout c76dc16
git -C ..\retrotool apply "$PWD\tools\retrotool-windows.patch"
cargo install --locked --path ..\retrotool\retrotool
```

Don't skip the patch. Some asset names aren't valid or unique on Windows, and without it 113 assets are lost, including Samus's gun.

### 2. Unpack the NSP

```powershell
mkdir -Force data\extracted | Out-Null
nstool -k keys\prod.keys -x / data\extracted\nsp (Get-Item data\*.nsp).FullName
```

### 3. Unpack the game files

The largest `.nca` file holds the game, and the `.tik` file unlocks it.

```powershell
$nca = Get-ChildItem data\extracted\nsp\*.nca | Sort-Object Length | Select-Object -Last 1
$tik = Get-Item data\extracted\nsp\*.tik
nstool -k keys\prod.keys --tik $tik.FullName -x /1 data\extracted\romfs $nca.FullName
```

### 4. Unpack the PAK archives

```powershell
$env:RUST_LOG = 'error'
$romfs = (Get-Item data\extracted\romfs).FullName
foreach ($pak in Get-ChildItem $romfs -Recurse -Filter *.pak) {
    $name = $pak.FullName.Substring($romfs.Length + 1) -replace '\.pak$'
    retrotool pak extract $pak.FullName "data\extracted\paks\$name"
}
Move-Item data\extracted\romfs\MaterialArchive.arc data\extracted
```

### 5. Check the result

This should print `31714`:

```powershell
(Get-ChildItem data\extracted\paks -Recurse -File).Count
```

If it does, delete the intermediate files:

```powershell
Remove-Item -Recurse data\extracted\nsp, data\extracted\romfs
```

The preprocessor reads these two:

```
data\extracted\
    MaterialArchive.arc
    paks\               one folder per PAK, for example paks\Preload\MPR1\SamusGunMP1\
```
