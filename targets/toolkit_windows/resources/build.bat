@echo off
setlocal EnableExtensions DisableDelayedExpansion
cd /d "%~dp0" || exit /b 1
set "AUTOMATIC="
if "%~1"=="" set "AUTOMATIC=1"
if not "%~5"=="" goto usage
set "TA_INPUT=%~1"
set "LOADER_INPUT=%~2"
set "QMCS_INPUT=%~3"
set "OUTPUT_DIR=%~4"
if not defined TA_INPUT set "TA_INPUT=images\uefisecapp.img"
if not defined LOADER_INPUT set "LOADER_INPUT=images\android_esp.img"
if not defined QMCS_INPUT set "QMCS_INPUT=-"
if not defined OUTPUT_DIR set "OUTPUT_DIR=output"
set "TA_INPUT=%TA_INPUT:/=\%"
set "LOADER_INPUT=%LOADER_INPUT:/=\%"
set "QMCS_INPUT=%QMCS_INPUT:/=\%"
set "OUTPUT_DIR=%OUTPUT_DIR:/=\%"
if not defined AUTOMATIC goto inputs_ready
if not exist "%TA_INPUT%" set "TA_INPUT=-"
if not exist "%LOADER_INPUT%" if exist "images\abl.img" set "LOADER_INPUT=images\abl.img"
if not exist "%LOADER_INPUT%" if exist "images\LinuxLoader.efi" set "LOADER_INPUT=images\LinuxLoader.efi"
if not exist "%LOADER_INPUT%" set "LOADER_INPUT=-"
if exist "images\qmcs.img" set "QMCS_INPUT=images\qmcs.img"
set "OUTPUT_NUMBER=1"
set "OUTPUT_DIR=.hawi-work-1"
:choose_output
if not exist "%OUTPUT_DIR%" goto inputs_ready
set /a OUTPUT_NUMBER+=1 >nul
set "OUTPUT_DIR=.hawi-work-%OUTPUT_NUMBER%"
goto choose_output
:inputs_ready
if not "%TA_INPUT%"=="-" if not exist "%TA_INPUT%" goto usage
if not "%LOADER_INPUT%"=="-" if not exist "%LOADER_INPUT%" goto usage
if not "%QMCS_INPUT%"=="-" if not exist "%QMCS_INPUT%" goto usage
if "%TA_INPUT%"=="-" if "%LOADER_INPUT%"=="-" if "%QMCS_INPUT%"=="-" goto usage
if exist "%OUTPUT_DIR%" (
  echo Output directory must be new
  goto failed
)
mkdir "%OUTPUT_DIR%" || goto failed
if defined AUTOMATIC goto ta_patch
mkdir "%OUTPUT_DIR%\efisp" "%OUTPUT_DIR%\qmcs\EFI\Boot" || goto failed
copy /Y "efisp\BOOTENTRIES" "%OUTPUT_DIR%\efisp\BOOTENTRIES" >nul
if errorlevel 1 goto failed
xcopy /E /I /Y "efisp\tools" "%OUTPUT_DIR%\efisp\tools" >nul
if errorlevel 1 goto failed
copy /Y "bds.efi" "%OUTPUT_DIR%\qmcs\EFI\Boot\bds.efi" >nul
if errorlevel 1 goto failed
:ta_patch
if "%TA_INPUT%"=="-" (
  echo Skipped: uefisecapp.img
  goto loader_patch
)
bin\hawi_ta.exe "%TA_INPUT%" "%OUTPUT_DIR%\uefisecapp.img"
if errorlevel 1 goto failed
:loader_patch
if "%LOADER_INPUT%"=="-" (
  echo Skipped: android_esp.img / abl.img / LinuxLoader.efi
  goto qmcs_patch
)
if not exist "%OUTPUT_DIR%\efisp" mkdir "%OUTPUT_DIR%\efisp"
bin\patch_abl.exe "%LOADER_INPUT%" "%OUTPUT_DIR%\efisp\boot.efi" >"%OUTPUT_DIR%\patch_log.txt" 2>&1
if not errorlevel 1 (
  type "%OUTPUT_DIR%\patch_log.txt"
  copy /Y "%LOADER_INPUT%" "%OUTPUT_DIR%\ABL_original.efi" >nul
  if errorlevel 1 goto failed
  goto loader_done
)
mkdir "%OUTPUT_DIR%\extracted" || goto failed
bin\extractfv.exe -o "%OUTPUT_DIR%\extracted" "%LOADER_INPUT%"
if errorlevel 1 goto failed
bin\patch_abl.exe "%OUTPUT_DIR%\extracted\LinuxLoader.efi" "%OUTPUT_DIR%\efisp\boot.efi" >"%OUTPUT_DIR%\patch_log.txt" 2>&1
if errorlevel 1 (
  type "%OUTPUT_DIR%\patch_log.txt"
  goto failed
)
type "%OUTPUT_DIR%\patch_log.txt"
move /Y "%OUTPUT_DIR%\extracted\LinuxLoader.efi" "%OUTPUT_DIR%\ABL_original.efi" >nul
if errorlevel 1 goto failed
rmdir "%OUTPUT_DIR%\extracted" 2>nul
:loader_done
bin\hawi_image.exe settings "%OUTPUT_DIR%\efisp\settings.fat"
if errorlevel 1 goto failed
:qmcs_patch
if "%QMCS_INPUT%"=="-" (
  echo Skipped: qmcs.img
  goto completed
)
bin\hawi_image.exe geometry "%QMCS_INPUT%" >"%OUTPUT_DIR%\geometry.tmp"
if errorlevel 1 goto failed
for /f "usebackq tokens=1" %%S in ("%OUTPUT_DIR%\geometry.tmp") do set "SECTOR_BYTES=%%S"
del "%OUTPUT_DIR%\geometry.tmp"
if not defined SECTOR_BYTES goto failed
bin\hawi_image.exe qmcs "%QMCS_INPUT%" "bds.efi" "%SECTOR_BYTES%" "%OUTPUT_DIR%\qmcs.img"
if errorlevel 1 goto failed
if not exist "%OUTPUT_DIR%\qmcs\EFI\Boot" mkdir "%OUTPUT_DIR%\qmcs\EFI\Boot"
copy /Y "bds.efi" "%OUTPUT_DIR%\qmcs\EFI\Boot\bds.efi" >nul
if errorlevel 1 goto failed
:completed
if not defined AUTOMATIC goto report
if exist "%OUTPUT_DIR%\uefisecapp.img" (
  move /Y "%OUTPUT_DIR%\uefisecapp.img" "uefisecapp.img" >nul
  if errorlevel 1 goto failed
)
if not exist "%OUTPUT_DIR%\efisp\boot.efi" goto publish_qmcs
if not exist "efisp" mkdir "efisp"
move /Y "%OUTPUT_DIR%\efisp\boot.efi" "efisp\boot.efi" >nul
if errorlevel 1 goto failed
if exist "efisp\settings.fat" (
  del "%OUTPUT_DIR%\efisp\settings.fat" || goto failed
) else (
  move /Y "%OUTPUT_DIR%\efisp\settings.fat" "efisp\settings.fat" >nul
  if errorlevel 1 goto failed
)
move /Y "%OUTPUT_DIR%\ABL_original.efi" "ABL_original.efi" >nul
if errorlevel 1 goto failed
move /Y "%OUTPUT_DIR%\patch_log.txt" "patch_log.txt" >nul
if errorlevel 1 goto failed
:publish_qmcs
if not exist "%OUTPUT_DIR%\qmcs.img" goto cleanup
if not exist "qmcs\EFI\Boot" mkdir "qmcs\EFI\Boot"
move /Y "%OUTPUT_DIR%\qmcs.img" "qmcs.img" >nul
if errorlevel 1 goto failed
move /Y "%OUTPUT_DIR%\qmcs\EFI\Boot\bds.efi" "qmcs\EFI\Boot\bds.efi" >nul
if errorlevel 1 goto failed
:cleanup
rmdir "%OUTPUT_DIR%\efisp" "%OUTPUT_DIR%\qmcs\EFI\Boot" "%OUTPUT_DIR%\qmcs\EFI" "%OUTPUT_DIR%\qmcs" "%OUTPUT_DIR%" 2>nul
set "OUTPUT_DIR=."
:report
if not "%TA_INPUT%"=="-" echo Completed: "%OUTPUT_DIR%\uefisecapp.img"
if not "%LOADER_INPUT%"=="-" echo Completed: "%OUTPUT_DIR%\efisp\boot.efi"
if not "%QMCS_INPUT%"=="-" echo Completed: "%OUTPUT_DIR%\qmcs.img"
if defined AUTOMATIC pause
exit /b 0
:usage
echo Put any supported images in images, then double-click build.bat. Missing images are skipped.
echo Supported: uefisecapp.img, android_esp.img ^(or abl.img / LinuxLoader.efi^), qmcs.img.
echo Usage: build.bat ^<uefisecapp.img or -^> ^<loader.efi^|android_esp.img or -^> [qmcs.img or -] [new-output-dir]
:failed
echo Patch failed.
if defined OUTPUT_DIR if exist "%OUTPUT_DIR%" echo Details: "%OUTPUT_DIR%"
if defined AUTOMATIC pause
exit /b 1
