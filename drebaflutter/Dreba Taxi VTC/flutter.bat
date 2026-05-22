@echo off
REM Raccourci : meme chose que "flutter" mais sans PATH systeme
set "FLUTTER_BAT=C:\Users\T460s\Downloads\flutter\bin\flutter.bat"
if not exist "%FLUTTER_BAT%" (
  echo Flutter introuvable : %FLUTTER_BAT%
  exit /b 1
)
"%FLUTTER_BAT%" %*
