@echo off
setlocal
cd /d "%~dp0"

rem Usage: build.bat [release]
rem Every generated file goes to build\debug or build\release.

rem Outside an x64 developer prompt, load the MSVC environment first.
set "PATH=%PATH%;%ProgramFiles(x86)%\Microsoft Visual Studio\Installer"
if not "%VSCMD_ARG_TGT_ARCH%"=="x64" for /f "delims=" %%i in ('vswhere.exe -latest -property installationPath') do call "%%i\VC\Auxiliary\Build\vcvars64.bat" >nul

set config=debug
set c_opts=-Od -MTd
set lnk_opts=
if /i "%1"=="release" (
    set config=release
    set c_opts=-O2 -MT -DNDEBUG
    set lnk_opts=-OPT:REF -OPT:ICF
)
set out=build\%config%
set c_opts=-nologo -c -W4 -std:c++20 -Z7 -Isrc -Fo%out%\ %c_opts%
set lnk_opts=-NOLOGO -DEBUG:FULL -INCREMENTAL:NO -SUBSYSTEM:CONSOLE %lnk_opts%
if not exist %out% mkdir %out%

echo [build] %config%

cl %c_opts% src\core\core.cpp || exit /b 1
lib -NOLOGO %out%\core.obj -OUT:%out%\core.lib || exit /b 1

cl %c_opts% src\cli\cli.cpp || exit /b 1
link %lnk_opts% %out%\cli.obj %out%\core.lib -OUT:%out%\mprime.exe || exit /b 1
