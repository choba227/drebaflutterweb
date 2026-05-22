# Installe / verifie le Android SDK pour Flutter (Windows, ASCII only)
# Usage:
#   .\scripts\install_android_sdk.ps1
#   .\scripts\install_android_sdk.ps1 -SdkRoot "C:\Users\T460s\AppData\Local\Android\Sdk"

param(
    [string]$SdkRoot = $env:ANDROID_HOME
)

$ErrorActionPreference = "Stop"
$FlutterRoot = if ($env:FLUTTER_ROOT) { $env:FLUTTER_ROOT } else { "C:\Users\T460s\Downloads\flutter" }
$flutterBat = Join-Path $FlutterRoot "bin\flutter.bat"

if ([string]::IsNullOrWhiteSpace($SdkRoot)) {
    $SdkRoot = Join-Path $env:LOCALAPPDATA "Android\Sdk"
}

Write-Host "SDK cible: $SdkRoot" -ForegroundColor Cyan

function Find-SdkManager {
    param([string]$Root)
    $patterns = @(
        (Join-Path $Root "cmdline-tools\latest\bin\sdkmanager.bat"),
        (Join-Path $Root "cmdline-tools\bin\sdkmanager.bat"),
        (Join-Path $env:LOCALAPPDATA "Android\Sdk\cmdline-tools\latest\bin\sdkmanager.bat")
    )
    foreach ($p in $patterns) {
        if (Test-Path $p) { return $p }
    }
    $studio = Get-ChildItem "$env:ProgramFiles\Android\Android Studio" -Recurse -Filter "sdkmanager.bat" -ErrorAction SilentlyContinue -Depth 12 | Select-Object -First 1
    if ($studio) { return $studio.FullName }
    return $null
}

if (-not (Test-Path $SdkRoot)) {
    New-Item -ItemType Directory -Path $SdkRoot -Force | Out-Null
    Write-Host "Dossier SDK cree: $SdkRoot"
}

$sdkmanager = Find-SdkManager -Root $SdkRoot

if (-not $sdkmanager) {
    Write-Host ""
    Write-Host "sdkmanager introuvable. Installez le SDK depuis Android Studio:" -ForegroundColor Yellow
    Write-Host "  1) Ouvrez Android Studio" -ForegroundColor White
    Write-Host "  2) Ecran d accueil: More Actions > SDK Manager" -ForegroundColor White
    Write-Host "     (ou File > Settings > Languages and Frameworks > Android SDK)" -ForegroundColor White
    Write-Host "  3) En haut: Android SDK Location = $SdkRoot" -ForegroundColor White
    Write-Host "  4) Onglet SDK Platforms: cochez Android 14 ou 15 (API 34/35)" -ForegroundColor White
    Write-Host "  5) Onglet SDK Tools, cochez TOUT ceci:" -ForegroundColor White
    Write-Host "     - Android SDK Build-Tools" -ForegroundColor White
    Write-Host "     - Android SDK Platform-Tools" -ForegroundColor White
    Write-Host "     - Android SDK Command-line Tools (latest)" -ForegroundColor White
    Write-Host "     - Android Emulator (optionnel)" -ForegroundColor White
    Write-Host "  6) Apply > OK, attendez la fin du telechargement" -ForegroundColor White
    Write-Host "  7) Relancez: .\scripts\install_android_sdk.ps1" -ForegroundColor White
    Write-Host ""
    Write-Host "Si SDK Manager dit rien n est installe: bouton Edit a cote du chemin SDK," -ForegroundColor Yellow
    Write-Host "choisissez un dossier vide ou: $SdkRoot puis Apply." -ForegroundColor Yellow
    exit 1
}

Write-Host "sdkmanager: $sdkmanager" -ForegroundColor Green
Write-Host "Installation des paquets (peut prendre plusieurs minutes)..." -ForegroundColor Cyan

$packages = @(
    "platform-tools",
    "platforms;android-35",
    "platforms;android-34",
    "build-tools;35.0.0",
    "cmdline-tools;latest"
)

& $sdkmanager --sdk_root=$SdkRoot $packages
if ($LASTEXITCODE -ne 0) {
    Write-Host "Erreur sdkmanager. Essayez en admin ou via Android Studio SDK Manager." -ForegroundColor Red
    exit $LASTEXITCODE
}

$adb = Join-Path $SdkRoot "platform-tools\adb.exe"
if (-not (Test-Path $adb)) {
    Write-Host "platform-tools manquant apres installation." -ForegroundColor Red
    exit 1
}

$env:ANDROID_HOME = $SdkRoot
$env:ANDROID_SDK_ROOT = $SdkRoot
[Environment]::SetEnvironmentVariable("ANDROID_HOME", $SdkRoot, "User")
[Environment]::SetEnvironmentVariable("ANDROID_SDK_ROOT", $SdkRoot, "User")

$localProps = Join-Path (Split-Path $PSScriptRoot -Parent) "android\local.properties"
$sdkDirLine = "sdk.dir=$($SdkRoot -replace '\\','\\')"
Set-Content -Path $localProps -Value $sdkDirLine -Encoding ASCII

if (Test-Path $flutterBat) {
    & $flutterBat config --android-sdk $SdkRoot | Out-Null
    Write-Host ""
    Write-Host "flutter doctor:" -ForegroundColor Cyan
    & $flutterBat doctor
}

Write-Host ""
Write-Host "SDK OK. Fermez et rouvrez le terminal, puis: .\build_apk.bat" -ForegroundColor Green
