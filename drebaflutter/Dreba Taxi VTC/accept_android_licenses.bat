@echo off
REM Definir ANDROID_HOME et accepter les licences Android pour Flutter
set ANDROID_HOME=C:\Users\T460s\AppData\Local\Android\Sdk
set PATH=%ANDROID_HOME%\platform-tools;%ANDROID_HOME%\cmdline-tools\latest\bin;%PATH%
echo ANDROID_HOME=%ANDROID_HOME%
echo.
echo Acceptation des licences Android (repondez y a chaque question)...
flutter doctor --android-licenses
echo.
echo Termine. Relancez: flutter doctor -v
pause
