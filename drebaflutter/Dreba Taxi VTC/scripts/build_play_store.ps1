# Build App Bundle (.aab) pour Google Play — Dréba VTC
#
# Usage :
#   .\scripts\build_play_store.ps1
#   .\scripts\build_play_store.ps1 -SetupSigning -GeneratePassword
#   .\scripts\build_play_store.ps1 -FlutterRoot "C:\Users\T460s\Downloads\flutter"

param(
    [string]$FlutterRoot = $env:FLUTTER_ROOT,
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [switch]$SetupSigning,
    [switch]$GeneratePassword,
    [string]$StorePassword = "",
    [switch]$SkipClean
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path $PSScriptRoot -Parent

if ([string]::IsNullOrWhiteSpace($FlutterRoot)) {
    $FlutterRoot = "C:\Users\T460s\Downloads\flutter"
}
$flutterBat = Join-Path $FlutterRoot "bin\flutter.bat"
if (-not (Test-Path $flutterBat)) {
    throw "Flutter introuvable : $flutterBat"
}

$keyProps = Join-Path $ProjectRoot "android\key.properties"
$localKeystore = Join-Path $ProjectRoot "android\upload-keystore.jks"
$cloudKeystore = "/opt/cursor/artifacts/play-store-release/upload-keystore.jks"
if (-not [string]::IsNullOrWhiteSpace($env:PLAY_UPLOAD_KEYSTORE)) {
    $cloudKeystore = $env:PLAY_UPLOAD_KEYSTORE
}

$keystore = $null
foreach ($candidate in @($cloudKeystore, $localKeystore)) {
    if (Test-Path $candidate) {
        $keystore = $candidate
        break
    }
}

if ($SetupSigning) {
    Write-Host ">> Configuration signature release..." -ForegroundColor Cyan
    $setupArgs = @("-ExecutionPolicy", "Bypass", "-File", (Join-Path $PSScriptRoot "setup_play_signing.ps1"))
    if ($GeneratePassword) { $setupArgs += "-GeneratePassword" }
    if (-not [string]::IsNullOrWhiteSpace($StorePassword)) {
        $setupArgs += "-StorePassword"
        $setupArgs += $StorePassword
    }
    & powershell -NoProfile @setupArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    if (Test-Path $localKeystore) { $keystore = $localKeystore }
}

if (-not (Test-Path $keyProps) -or [string]::IsNullOrWhiteSpace($keystore) -or -not (Test-Path $keystore)) {
    Write-Host ""
    Write-Host "Signature manquante (keystore Play ou android/key.properties)." -ForegroundColor Red
    Write-Host "Attendu : /opt/cursor/artifacts/play-store-release/upload-keystore.jks" -ForegroundColor Yellow
    Write-Host "ou copie locale android/upload-keystore.jks + android/key.properties" -ForegroundColor Yellow
    exit 1
}

Write-Host ">> Keystore release : $keystore" -ForegroundColor Cyan

if ([string]::IsNullOrWhiteSpace($AndroidSdk)) {
    $candidates = @(
        "$env:LOCALAPPDATA\Android\Sdk",
        "$env:USERPROFILE\AppData\Local\Android\Sdk"
    )
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c "platform-tools\adb.exe")) {
            $AndroidSdk = $c
            break
        }
    }
}
if ([string]::IsNullOrWhiteSpace($AndroidSdk)) {
    throw "Android SDK introuvable. Installez Android Studio."
}

$env:ANDROID_HOME = $AndroidSdk
$env:ANDROID_SDK_ROOT = $AndroidSdk
& $flutterBat config --android-sdk $AndroidSdk | Out-Null

$localProps = Join-Path $ProjectRoot "android\local.properties"
$sdkDirLine = "sdk.dir=$($AndroidSdk -replace '\\','\\')"
Set-Content -Path $localProps -Value $sdkDirLine

Set-Location $ProjectRoot

if (-not $SkipClean) {
    Write-Host ">> flutter clean" -ForegroundColor Cyan
    & $flutterBat clean
}

Write-Host ">> flutter pub get" -ForegroundColor Cyan
& $flutterBat pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ">> flutter build appbundle --release" -ForegroundColor Cyan
& $flutterBat build appbundle --release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$aab = Join-Path $ProjectRoot "build\app\outputs\bundle\release\app-release.aab"
if (Test-Path $aab) {
    $sizeMb = [math]::Round((Get-Item $aab).Length / 1MB, 2)
    Write-Host ""
    Write-Host "=== App Bundle Play Store pret ===" -ForegroundColor Green
    Write-Host "  $aab" -ForegroundColor Green
    Write-Host "  Taille : $sizeMb MB" -ForegroundColor Green
    Write-Host ""
    Write-Host "Play Console > Production > Creer une version > Televerser ce fichier .aab" -ForegroundColor Cyan
} else {
    Write-Host "Build termine. Verifiez build\app\outputs\bundle\release\" -ForegroundColor Yellow
}
