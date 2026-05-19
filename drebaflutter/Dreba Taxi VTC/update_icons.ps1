# Script pour remplacer les icônes par le logo DREBA
# Exécuter: powershell -ExecutionPolicy Bypass -File update_icons.ps1

$ErrorActionPreference = "Stop"
$scriptPath = Split-Path -Parent $MyInvocation.MyCommand.Path
$logoSource = Join-Path $scriptPath "assets\icons\Logo_dreba.png"

if (-not (Test-Path $logoSource)) {
    Write-Host "ERREUR: Logo introuvable: $logoSource" -ForegroundColor Red
    exit 1
}

Write-Host "Mise à jour des icônes avec le logo DREBA..." -ForegroundColor Cyan

# Android - mipmap
$androidRes = Join-Path $scriptPath "android\app\src\main\res"
$mipmapFolders = @("mipmap-mdpi", "mipmap-hdpi", "mipmap-xhdpi", "mipmap-xxhdpi", "mipmap-xxxhdpi")
foreach ($folder in $mipmapFolders) {
    $destDir = Join-Path $androidRes $folder
    if (-not (Test-Path $destDir)) { New-Item -ItemType Directory -Path $destDir -Force | Out-Null }
    Copy-Item $logoSource (Join-Path $destDir "ic_launcher.png") -Force
    Write-Host "  Android: $folder\ic_launcher.png" -ForegroundColor Green
}

# iOS - AppIcon.appiconset (copie pour toutes les tailles - Xcode redimensionne)
$iosDir = Join-Path $scriptPath "ios\Runner\Assets.xcassets\AppIcon.appiconset"
$iosFiles = @(
    "Icon-App-20x20@1x.png", "Icon-App-20x20@2x.png", "Icon-App-20x20@3x.png",
    "Icon-App-29x29@1x.png", "Icon-App-29x29@2x.png", "Icon-App-29x29@3x.png",
    "Icon-App-40x40@1x.png", "Icon-App-40x40@2x.png", "Icon-App-40x40@3x.png",
    "Icon-App-50x50@1x.png", "Icon-App-50x50@2x.png",
    "Icon-App-57x57@1x.png", "Icon-App-57x57@2x.png",
    "Icon-App-60x60@2x.png", "Icon-App-60x60@3x.png",
    "Icon-App-72x72@1x.png", "Icon-App-72x72@2x.png",
    "Icon-App-76x76@1x.png", "Icon-App-76x76@2x.png",
    "Icon-App-83.5x83.5@2x.png", "Icon-App-1024x1024@1x.png"
)
foreach ($f in $iosFiles) {
    Copy-Item $logoSource (Join-Path $iosDir $f) -Force
    Write-Host "  iOS: $f" -ForegroundColor Green
}

# Web
$webDir = Join-Path $scriptPath "web"
if (Test-Path $webDir) {
    Copy-Item $logoSource (Join-Path $webDir "favicon.png") -Force
    Copy-Item $logoSource (Join-Path $webDir "icons\Icon-192.png") -Force
    Copy-Item $logoSource (Join-Path $webDir "icons\Icon-512.png") -Force
    if (Test-Path (Join-Path $webDir "icons\Icon-maskable-192.png")) {
        Copy-Item $logoSource (Join-Path $webDir "icons\Icon-maskable-192.png") -Force
        Copy-Item $logoSource (Join-Path $webDir "icons\Icon-maskable-512.png") -Force
    }
    Write-Host "  Web: favicon.png, Icon-192.png, Icon-512.png" -ForegroundColor Green
}

Write-Host ""
Write-Host "Icônes mises à jour avec succès!" -ForegroundColor Green
