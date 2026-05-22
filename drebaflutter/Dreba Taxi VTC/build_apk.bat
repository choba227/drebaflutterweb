@echo off
REM Build APK release — utilise le SDK Flutter local (pas besoin de "flutter" dans le PATH)
setlocal
set "FLUTTER_ROOT=C:\Users\T460s\Downloads\flutter"
set "FLUTTER_BAT=%FLUTTER_ROOT%\bin\flutter.bat"

if not exist "%FLUTTER_BAT%" (
  echo [ERREUR] Flutter introuvable : %FLUTTER_BAT%
  echo Modifiez FLUTTER_ROOT dans build_apk.bat ou installez Flutter.
  exit /b 1
)

echo Si Android SDK manquant, lancez d abord: scripts\install_android_sdk.ps1
echo.

cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\build_apk_release.ps1" -FlutterRoot "%FLUTTER_ROOT%"
exit /b %ERRORLEVEL%
