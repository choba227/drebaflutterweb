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
$keystore = Join-Path $ProjectRoot "android\upload-keystore.jks"

if ($SetupSigning -or (-not (Test-Path $keyProps)) -or (-not (Test-Path $keystore))) {
    Write-Host ">> Configuration signature release..." -ForegroundColor Cyan
    $setupArgs = @("-ExecutionPolicy", "Bypass", "-File", (Join-Path $PSScriptRoot "setup_play_signing.ps1"))
    if ($GeneratePassword) { $setupArgs += "-GeneratePassword" }
    if (-not [string]::IsNullOrWhiteSpace($StorePassword)) {
        $setupArgs += "-StorePassword"
        $setupArgs += $StorePassword
    }
    & powershell -NoProfile @setupArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

if (-not (Test-Path $keyProps) -or -not (Test-Path $keystore)) {
    Write-Host ""
    Write-Host "Signature manquante. Lancez :" -ForegroundColor Red
    Write-Host "  .\scripts\setup_play_signing.ps1" -ForegroundColor Yellow
    Write-Host "ou :" -ForegroundColor Yellow
    Write-Host "  .\scripts\build_play_store.ps1 -SetupSigning -GeneratePassword" -ForegroundColor Yellow
    exit 1
}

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
