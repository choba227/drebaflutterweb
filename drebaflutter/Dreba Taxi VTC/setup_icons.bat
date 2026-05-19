@echo off
echo ========================================
echo Setup Android Launcher Icons
echo ========================================
echo.

cd /d "%~dp0"

set "RES_DIR=android\app\src\main\res"
set "ICON_SOURCE=..\..\..\Icon\Logo.png"

echo [1/3] Checking icon source...
if not exist "%ICON_SOURCE%" (
    echo ERROR: Icon source not found: %ICON_SOURCE%
    echo Please make sure Logo.png exists in the Icon folder
    pause
    exit /b 1
)
echo OK: Icon source found

echo.
echo [2/3] Creating mipmap directories...
if not exist "%RES_DIR%\mipmap-mdpi" (
    mkdir "%RES_DIR%\mipmap-mdpi"
    echo Created: mipmap-mdpi
)
if not exist "%RES_DIR%\mipmap-hdpi" (
    mkdir "%RES_DIR%\mipmap-hdpi"
    echo Created: mipmap-hdpi
)
if not exist "%RES_DIR%\mipmap-xhdpi" (
    mkdir "%RES_DIR%\mipmap-xhdpi"
    echo Created: mipmap-xhdpi
)
if not exist "%RES_DIR%\mipmap-xxhdpi" (
    mkdir "%RES_DIR%\mipmap-xxhdpi"
    echo Created: mipmap-xxhdpi
)
if not exist "%RES_DIR%\mipmap-xxxhdpi" (
    mkdir "%RES_DIR%\mipmap-xxxhdpi"
    echo Created: mipmap-xxxhdpi
)

echo.
echo [3/3] Copying icons...
copy /Y "%ICON_SOURCE%" "%RES_DIR%\mipmap-mdpi\ic_launcher.png" >nul && echo OK: mipmap-mdpi\ic_launcher.png
copy /Y "%ICON_SOURCE%" "%RES_DIR%\mipmap-hdpi\ic_launcher.png" >nul && echo OK: mipmap-hdpi\ic_launcher.png
copy /Y "%ICON_SOURCE%" "%RES_DIR%\mipmap-xhdpi\ic_launcher.png" >nul && echo OK: mipmap-xhdpi\ic_launcher.png
copy /Y "%ICON_SOURCE%" "%RES_DIR%\mipmap-xxhdpi\ic_launcher.png" >nul && echo OK: mipmap-xxhdpi\ic_launcher.png
copy /Y "%ICON_SOURCE%" "%RES_DIR%\mipmap-xxxhdpi\ic_launcher.png" >nul && echo OK: mipmap-xxxhdpi\ic_launcher.png

echo.
echo ========================================
echo SUCCESS: All icons created!
echo ========================================
echo.
echo You can now run: flutter build apk
echo.
pause
