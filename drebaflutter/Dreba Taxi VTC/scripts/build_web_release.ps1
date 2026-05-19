# Build Flutter Web et copie vers /app (racine du repo) pour Firebase Hosting.
# Usage (depuis ce dossier "Dreba Taxi VTC") :
#   .\scripts\build_web_release.ps1
# Puis à la racine du repo : firebase deploy --only hosting

$ErrorActionPreference = "Stop"
$ProjectDir = Split-Path -Parent $PSScriptRoot
$RepoRoot = Split-Path -Parent (Split-Path -Parent $ProjectDir)
$OutDir = Join-Path $RepoRoot "app"

Write-Host ">> Projet Flutter: $ProjectDir"
Write-Host ">> Destination hosting: $OutDir"

Set-Location $ProjectDir

# Client ID Google Sign-In (optionnel)
$envPath = Join-Path $ProjectDir ".env.local"
if (Test-Path $envPath) {
    Write-Host ">> Injection GOOGLE_SIGNIN_CLIENT_ID depuis .env.local"
    node (Join-Path $ProjectDir "scripts\inject_web_client_id.js")
}

Write-Host ">> flutter pub get"
flutter pub get

Write-Host ">> flutter build web --release --base-href /app/"
flutter build web --release --base-href /app/

$BuildWeb = Join-Path $ProjectDir "build\web"
if (-not (Test-Path $BuildWeb)) {
    throw "Build introuvable: $BuildWeb"
}

if (Test-Path $OutDir) {
    Remove-Item -Recurse -Force $OutDir
}
New-Item -ItemType Directory -Path $OutDir | Out-Null
Copy-Item -Path (Join-Path $BuildWeb "*") -Destination $OutDir -Recurse -Force

Write-Host ""
Write-Host "OK — App web copiée dans: $OutDir"
Write-Host "Déployer: cd $RepoRoot ; firebase deploy --only hosting"
Write-Host "URL: https://testvtc-3ba2b.web.app/app/"
