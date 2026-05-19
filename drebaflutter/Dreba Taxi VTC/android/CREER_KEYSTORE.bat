@echo off
chcp 65001 >nul
title Dréba VTC - Création du keystore
echo.
echo Lancement du script PowerShell...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0create_keystore.ps1"
echo.
pause
