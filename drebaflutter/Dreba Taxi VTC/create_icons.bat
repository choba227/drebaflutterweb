@echo off
cd /d "%~dp0"
set RES_DIR=android\app\src\main\res
set ICON_SOURCE=assets\icons\Logo_dreba.png

echo Creating mipmap directories...
if not exist "%RES_DIR%\mipmap-mdpi" mkdir "%RES_DIR%\mipmap-mdpi"
if not exist "%RES_DIR%\mipmap-hdpi" mkdir "%RES_DIR%\mipmap-hdpi"
if not exist "%RES_DIR%\mipmap-xhdpi" mkdir "%RES_DIR%\mipmap-xhdpi"
if not exist "%RES_DIR%\mipmap-xxhdpi" mkdir "%RES_DIR%\mipmap-xxhdpi"
if not exist "%RES_DIR%\mipmap-xxxhdpi" mkdir "%RES_DIR%\mipmap-xxxhdpi"

echo Copying icons...
copy "%ICON_SOURCE%" "%RES_DIR%\mipmap-mdpi\ic_launcher.png" >nul
copy "%ICON_SOURCE%" "%RES_DIR%\mipmap-hdpi\ic_launcher.png" >nul
copy "%ICON_SOURCE%" "%RES_DIR%\mipmap-xhdpi\ic_launcher.png" >nul
copy "%ICON_SOURCE%" "%RES_DIR%\mipmap-xxhdpi\ic_launcher.png" >nul
copy "%ICON_SOURCE%" "%RES_DIR%\mipmap-xxxhdpi\ic_launcher.png" >nul

echo Icons created successfully!
pause
