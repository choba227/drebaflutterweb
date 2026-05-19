# Script pour créer les icônes de lancement Android
# Exécutez ce script depuis le dossier du projet Flutter

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Création des icônes de lancement Android" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

$scriptPath = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $scriptPath

$resDir = Join-Path $scriptPath "android\app\src\main\res"
$iconSource = Join-Path $scriptPath "assets\icons\Logo_dreba.png"

# Vérifier que le logo source existe
if (-not (Test-Path $iconSource)) {
    Write-Host "ERREUR: Logo source introuvable: $iconSource" -ForegroundColor Red
    Write-Host "Veuillez vérifier que Logo_dreba.png existe dans assets/icons/" -ForegroundColor Red
    Read-Host "Appuyez sur Entrée pour quitter"
    exit 1
}

Write-Host "[1/3] Logo source trouvé: $iconSource" -ForegroundColor Green
Write-Host ""

# Créer les dossiers mipmap
$densityFolders = @("mipmap-mdpi", "mipmap-hdpi", "mipmap-xhdpi", "mipmap-xxhdpi", "mipmap-xxxhdpi")

Write-Host "[2/3] Création des dossiers mipmap..." -ForegroundColor Yellow
foreach ($folder in $densityFolders) {
    $fullPath = Join-Path $resDir $folder
    if (-not (Test-Path $fullPath)) {
        New-Item -ItemType Directory -Path $fullPath -Force | Out-Null
        Write-Host "  ✓ Créé: $folder" -ForegroundColor Green
    } else {
        Write-Host "  → Existe déjà: $folder" -ForegroundColor Gray
    }
}

Write-Host ""
Write-Host "[3/3] Copie des icônes..." -ForegroundColor Yellow
foreach ($folder in $densityFolders) {
    $iconPath = Join-Path $resDir "$folder\ic_launcher.png"
    Copy-Item $iconSource $iconPath -Force
    if (Test-Path $iconPath) {
        Write-Host "  ✓ $folder\ic_launcher.png" -ForegroundColor Green
    } else {
        Write-Host "  ✗ ERREUR: $folder\ic_launcher.png" -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "SUCCÈS: Toutes les icônes ont été créées!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Vous pouvez maintenant exécuter: flutter build apk" -ForegroundColor Yellow
Write-Host ""
Read-Host "Appuyez sur Entrée pour quitter"
