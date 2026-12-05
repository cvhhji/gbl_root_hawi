@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "TA_INPUT=%~1"
set "LOADER_INPUT=%~2"
set "QMCS_INPUT=%~3"
set "OUTPUT_DIR=%~4"
if not defined TA_INPUT set "TA_INPUT=images\uefisecapp.img"
if not defined LOADER_INPUT set "LOADER_INPUT=images\android_esp.img"
if not defined QMCS_INPUT set "QMCS_INPUT=-"
if not defined OUTPUT_DIR set "OUTPUT_DIR=output"
if not exist "%TA_INPUT%" goto usage
if not exist "%LOADER_INPUT%" goto usage
if exist "%OUTPUT_DIR%" (
  echo Output directory must be new
  exit /b 1
)
mkdir "%OUTPUT_DIR%\efisp" "%OUTPUT_DIR%\qmcs\EFI\Boot" || exit /b 1
xcopy /E /I /Y "efisp" "%OUTPUT_DIR%\efisp" >nul
if errorlevel 1 exit /b 1
copy /Y "bds.efi" "%OUTPUT_DIR%\qmcs\EFI\Boot\bds.efi" >nul
if errorlevel 1 exit /b 1
bin\hawi_ta.exe "%TA_INPUT%" "%OUTPUT_DIR%\uefisecapp.img"
if errorlevel 1 exit /b 1
bin\patch_abl.exe "%LOADER_INPUT%" "%OUTPUT_DIR%\efisp\boot.efi"
if not errorlevel 1 goto loader_done
mkdir "%OUTPUT_DIR%\extracted" || exit /b 1
bin\extractfv.exe -o "%OUTPUT_DIR%\extracted" "%LOADER_INPUT%"
if errorlevel 1 exit /b 1
bin\patch_abl.exe "%OUTPUT_DIR%\extracted\LinuxLoader.efi" "%OUTPUT_DIR%\efisp\boot.efi"
if errorlevel 1 exit /b 1
del "%OUTPUT_DIR%\extracted\LinuxLoader.efi" || exit /b 1
:loader_done
bin\hawi_image.exe settings "%OUTPUT_DIR%\efisp\settings.fat"
if errorlevel 1 exit /b 1
if "%QMCS_INPUT%"=="-" goto completed
if not exist "%QMCS_INPUT%" (
  echo qmcs input not found
  exit /b 1
)
bin\hawi_image.exe geometry "%QMCS_INPUT%" >"%OUTPUT_DIR%\geometry.tmp"
if errorlevel 1 exit /b 1
for /f "usebackq tokens=1" %%S in ("%OUTPUT_DIR%\geometry.tmp") do set "SECTOR_BYTES=%%S"
del "%OUTPUT_DIR%\geometry.tmp"
if not defined SECTOR_BYTES exit /b 1
bin\hawi_image.exe qmcs "%QMCS_INPUT%" "bds.efi" "%SECTOR_BYTES%" "%OUTPUT_DIR%\qmcs.img"
if errorlevel 1 exit /b 1
:completed
echo Completed: %OUTPUT_DIR%\uefisecapp.img, %OUTPUT_DIR%\efisp\, %OUTPUT_DIR%\qmcs\
exit /b 0
:usage
echo Usage: build.bat ^<uefisecapp.img^> ^<loader.efi^|android_esp.img^> [qmcs.img or -] [new-output-dir]
exit /b 1
