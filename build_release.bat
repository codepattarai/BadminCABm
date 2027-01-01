@echo off
rem ==========================================================
rem  BadminCAB release build
rem
rem  BEFORE RUNNING: raise the version in pubspec.yaml
rem      version: 20.26.09+3
rem               -------- -
rem               |        +-- build number: MUST go up every
rem               |            time you upload to Google Play
rem               +----------- version name that users see
rem
rem  Keep this file in the project folder.
rem ==========================================================
setlocal
cd /d "%~dp0"

set VER=
for /f "tokens=2" %%v in ('findstr /b "version:" pubspec.yaml') do set VER=%%v
if "%VER%"=="" (echo No version found in pubspec.yaml & goto fail)

echo Current version: %VER%
choice /m "Have you updated the version for this release"
if errorlevel 2 (
  notepad pubspec.yaml
  echo Save the file, close Notepad and run this again.
  pause
  exit /b 0
)

findstr /c:"CHANGE-ME" lib\license_config.dart >nul && (echo Set serverUrl in lib\license_config.dart & goto fail)
findstr /c:"android.permission.INTERNET" android\app\src\main\AndroidManifest.xml >nul || (echo INTERNET permission is missing & goto fail)
if not exist android\key.properties echo WARNING: no key.properties. Google Play will reject a debug-signed build.

call flutter clean || goto fail
call flutter pub get || goto fail
rem No TRIAL_MINUTES here, so the release uses the normal trial length.
call flutter build appbundle --release || goto fail
call flutter build apk --release || goto fail
rem The following are for windows release
call flutter build windows --release || goto fail
call Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath ..\releases\BadminCAB-Windows-20.27.10.zip -Force || goto fail

if not exist ..\releases mkdir ..\releases
rem copy treats + as "join files", so use _ in file names.
set NAME=BadminCAB-%VER:+=_%
copy /y "build\app\outputs\bundle\release\app-release.aab" "..\releases\%NAME%.aab" || goto fail
copy /y "build\app\outputs\flutter-apk\app-release.apk" "..\releases\%NAME%.apk" || goto fail
echo.
echo DONE. Upload the .aab to Google Play; use the .apk for direct testing.
echo Files are in the releases folder beside your project.
pause
exit /b 0

:fail
echo BUILD STOPPED.
pause
exit /b 1
