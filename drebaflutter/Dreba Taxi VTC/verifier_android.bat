@echo off
REM Verifier la configuration Android pour Flutter
set ANDROID_HOME=C:\Users\T460s\AppData\Local\Android\Sdk
set PATH=%ANDROID_HOME%\platform-tools;%ANDROID_HOME%\cmdline-tools\latest\bin;%PATH%
echo ANDROID_HOME=%ANDROID_HOME%
echo.
echo === Flutter doctor ===
flutter doctor -v
echo.
pause
