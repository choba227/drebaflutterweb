@echo off
REM Copie les cmdline-tools de Documents vers le SDK Android pour Flutter
set SRC=C:\Users\T460s\Documents\cmdline-tools
set DEST=C:\Users\T460s\AppData\Local\Android\Sdk\cmdline-tools\latest

if not exist "%SRC%\bin\sdkmanager.bat" (
    echo ERREUR: Dossier source introuvable ou incomplet: %SRC%
    echo Verifiez que cmdline-tools est bien dans Documents.
    pause
    exit /b 1
)

echo Creation du dossier: %DEST%
mkdir "%DEST%" 2>nul

echo Copie des fichiers...
xcopy "%SRC%\*" "%DEST%\" /E /I /Y /Q

if exist "%DEST%\bin\sdkmanager.bat" (
    echo.
    echo OK - cmdline-tools installe dans le SDK Android.
    echo Chemin: %DEST%\bin\sdkmanager.bat
    echo.
    echo Prochaine etape: definissez ANDROID_HOME si pas fait:
    echo   ANDROID_HOME = C:\Users\T460s\AppData\Local\Android\Sdk
    echo.
    echo Puis lancez: accept_android_licenses.bat
) else (
    echo ERREUR: La copie a echoue.
)

pause
