@echo off
rem Tests the trial on a USB-connected phone with a short time limit.
rem Keep this file in the project folder (next to pubspec.yaml).
setlocal
cd /d "%~dp0"
set MIN=5
set PKG=com.codepattarai.badmincabm

echo A fresh trial ERASES this phone's app data (export your clubs first).
echo It also needs "DELETE FROM devices;" run in the Cloudflare D1 console.
choice /m "Start a fresh trial"
if errorlevel 2 goto build
adb shell pm clear %PKG%
echo Now run the DELETE in Cloudflare, then
pause

:build
call flutter build apk --debug --dart-define=TRIAL_MINUTES=%MIN% || goto fail
adb install -r build\app\outputs\flutter-apk\app-debug.apk || goto fail
adb shell svc power stayon usb
adb shell am start -n %PKG%/.MainActivity
call :status
echo.
echo Unlock the phone and leave the match timer stopped. Waiting %MIN% minutes...
set /a WAIT=%MIN%*60+30
timeout /t %WAIT% /nobreak
adb shell am force-stop %PKG%
adb shell am start -n %PKG%/.MainActivity
timeout /t 10 /nobreak >nul
call :status
adb exec-out screencap -p > trial_result.png
adb shell svc power stayon false
echo Screenshot saved as trial_result.png
pause
exit /b 0

:status
echo.
echo ---- License status ----
powershell -NoProfile -Command "$x = adb shell run-as %PKG% cat shared_prefs/FlutterSharedPreferences.xml | Out-String; if ($x -match 'lic2_pro') { 'PRO unlocked' } elseif ($x -match 'lic2_start. value=.(\d+)') { $left = %MIN% - ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() - [long]$Matches[1]) / 60000; if ($left -le 0) { 'TRIAL ENDED' } else { 'TRIAL: {0:N1} minutes left' -f $left } } else { 'No license record yet' }; if ($x -match 'lic2_number. value=.(\d+)') { 'Server record: yes, phone #' + $Matches[1] } else { 'Server record: none' }"
exit /b 0

:fail
echo FAILED. If the install reported a signature mismatch, export your data,
echo then run: adb uninstall %PKG%
pause
exit /b 1
