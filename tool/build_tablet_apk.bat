@echo off
REM ==========================================================================
REM  Builds the iGiya app for the class tablets (Android), FAST version.
REM  Use this for class, never "flutter run": a debug build is several times
REM  slower and uses more memory, which a basic tablet (ABC Tech X10 Plus) feels.
REM ==========================================================================
cd /d "%~dp0\.."
echo Building the release app (takes a few minutes the first time)...
call flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64
if errorlevel 1 goto :error
echo.
echo Done. Copy ONE of these to the tablets and open it to install:
echo   build\app\outputs\flutter-apk\app-arm64-v8a-release.apk    (most tablets, including ABC Tech X10 Plus)
echo   build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk  (only if the first one says "App not installed")
echo Or with the tablet connected by USB (USB debugging on):
echo   flutter install --release
pause
exit /b 0
:error
echo.
echo The build failed. Run "flutter doctor" and send the red lines.
pause
exit /b 1
