@echo off
REM Builds Prismatik (Release x64) on Windows.
REM Usage: build.bat            -> regenerate the solution and build
REM        build.bat nogen      -> build the existing Lightpack.sln only
REM Output: Software\bin\
REM
REM Override the Qt kit by setting QTDIR before running, e.g.
REM   set QTDIR=C:\Qt\6.12.1\msvc2022_64

setlocal
set "ROOT=%~dp0"
set "SW=%ROOT%Software"

if not defined QTDIR set "QTDIR=C:\Qt\6.12.1\msvc2022_64"
if not exist "%QTDIR%\bin\qmake.exe" (
    echo ERROR: qmake not found at "%QTDIR%\bin\qmake.exe". Set QTDIR to your Qt MSVC 64-bit kit.
    exit /b 1
)
set "PATH=%QTDIR%\bin;%PATH%"

REM --- Visual Studio developer environment ---
if defined VSCMD_VER goto :vsready
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
for /f "usebackq delims=" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.Component.MSBuild -property installationPath`) do set "VS_INSTALL_DIR=%%i"
if not defined VS_INSTALL_DIR (
    echo ERROR: Visual Studio with MSBuild not found.
    exit /b 1
)
REM VsDevCmd runs a bare "vswhere.exe" from the Installer folder, which fails
REM (harmlessly, but noisily) when NoDefaultCurrentDirectoryInExePath is set.
REM Clear it only for this call.
set "SAVED_NDCDIEP=%NoDefaultCurrentDirectoryInExePath%"
set "NoDefaultCurrentDirectoryInExePath="
call "%VS_INSTALL_DIR%\Common7\Tools\VsDevCmd.bat" -arch=amd64 -host_arch=amd64 >nul
set "VSDEV_RC=%errorlevel%"
if defined SAVED_NDCDIEP set "NoDefaultCurrentDirectoryInExePath=%SAVED_NDCDIEP%"
set "SAVED_NDCDIEP="
if not "%VSDEV_RC%"=="0" (
    echo ERROR: VsDevCmd.bat failed.
    exit /b 1
)
:vsready

pushd "%SW%" || exit /b 1

REM --- Local build settings (optional deps disabled by default) ---
if not exist build-vars.prf (
    echo Creating Software\build-vars.prf...
    > build-vars.prf (
        echo win32 {
        echo 	TARGET_ARCH = x86_64
        if exist "%ROOT%external-deps\bass\c\x64\bass.lib" if exist "%ROOT%external-deps\basswasapi\c\x64\basswasapi.lib" (
            echo 	DEFINES += BASS_SOUND_SUPPORT
            echo 	BASS_DIR = $$system_path^($$clean_path^($$PWD/../external-deps/bass^)^)
            echo 	BASSWASAPI_DIR = $$system_path^($$clean_path^($$PWD/../external-deps/basswasapi^)^)
        )
        echo }
    )
)
REM Sound visualization needs BASS + BASSWASAPI (https://www.un4seen.com/) in
REM external-deps\bass and external-deps\basswasapi; without them it is left out.

REM --- Generate solution ---
if /i "%~1"=="nogen" if exist Lightpack.sln goto :build
echo === Generating Lightpack.sln with qmake ===
call scripts\win32\generate_sln.bat
if errorlevel 1 (
    echo ERROR: Solution generation failed.
    popd & exit /b 1
)

:build
tasklist /fi "imagename eq Prismatik.exe" 2>nul | find /i "Prismatik.exe" >nul
if not errorlevel 1 (
    echo ERROR: Prismatik.exe is running and its binary cannot be overwritten.
    echo        Close Prismatik ^(including the tray icon^) and run this again.
    popd & exit /b 1
)
REM Prismatik may still be releasing the file right after it quits; wait up to 10s
set "EXE=%SW%\bin\Prismatik.exe"
set /a WAITED=0
:waitexe
if not exist "%EXE%" goto :exefree
(call ) 2>nul >>"%EXE%" && goto :exefree
if %WAITED% GEQ 10 (
    echo ERROR: Software\bin\Prismatik.exe is locked by another process.
    popd & exit /b 1
)
if %WAITED%==0 echo Waiting for Prismatik.exe to be released...
timeout /t 1 /nobreak >nul
set /a WAITED+=1
goto :waitexe
:exefree
echo === Building Release^|x64 ===
msbuild Lightpack.sln /p:Configuration=Release /p:Platform=x64 /m /nologo /v:m
set "RC=%errorlevel%"
popd
if not "%RC%"=="0" (
    echo BUILD FAILED ^(%RC%^)
    exit /b %RC%
)
echo.
echo BUILD SUCCEEDED - output in Software\bin\
exit /b 0
