@echo off
REM Build App Bundle (.aab) Google Play — Dréba VTC
setlocal
set "FLUTTER_ROOT=C:\Users\T460s\Downloads\flutter"
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\build_play_store.ps1" -FlutterRoot "%FLUTTER_ROOT%" -SetupSigning -GeneratePassword %*
exit /b %ERRORLEVEL%
