# Script PowerShell pour configurer Firebase sur Windows
# Usage: .\setup_firebase_windows.ps1

Write-Host "🔥 Configuration Firebase pour Dréba VTC" -ForegroundColor Cyan
Write-Host ""

# Vérifier que Flutter est installé
Write-Host "📋 Vérification des prérequis..." -ForegroundColor Yellow
try {
    $flutterVersion = flutter --version 2>&1 | Select-String "Flutter"
    Write-Host "✅ Flutter trouvé" -ForegroundColor Green
} catch {
    Write-Host "❌ Flutter n'est pas installé ou n'est pas dans le PATH" -ForegroundColor Red
    exit 1
}

# Vérifier que Dart est installé
try {
    $dartVersion = dart --version 2>&1
    Write-Host "✅ Dart trouvé" -ForegroundColor Green
} catch {
    Write-Host "❌ Dart n'est pas installé ou n'est pas dans le PATH" -ForegroundColor Red
    exit 1
}

Write-Host ""

# Installer FlutterFire CLI
Write-Host "📦 Installation de FlutterFire CLI..." -ForegroundColor Yellow
try {
    dart pub global activate flutterfire_cli
    Write-Host "✅ FlutterFire CLI installé" -ForegroundColor Green
} catch {
    Write-Host "⚠️ Erreur lors de l'installation de FlutterFire CLI" -ForegroundColor Yellow
    Write-Host "Essayez manuellement : dart pub global activate flutterfire_cli" -ForegroundColor Yellow
}

Write-Host ""

# Vérifier que nous sommes dans le bon répertoire
$currentDir = Get-Location
Write-Host "📁 Répertoire actuel : $currentDir" -ForegroundColor Cyan

# Vérifier l'existence des fichiers clés
Write-Host ""
Write-Host "🔍 Vérification des fichiers de configuration..." -ForegroundColor Yellow

$firebaseOptions = "lib\core\config\firebase_options.dart"
$androidManifest = "android\app\src\main\AndroidManifest.xml"
$iosInfoPlist = "ios\Runner\Info.plist"

if (Test-Path $firebaseOptions) {
    Write-Host "✅ firebase_options.dart trouvé" -ForegroundColor Green
} else {
    Write-Host "❌ firebase_options.dart introuvable" -ForegroundColor Red
}

if (Test-Path $androidManifest) {
    Write-Host "✅ AndroidManifest.xml trouvé" -ForegroundColor Green
} else {
    Write-Host "❌ AndroidManifest.xml introuvable" -ForegroundColor Red
}

if (Test-Path $iosInfoPlist) {
    Write-Host "✅ Info.plist trouvé" -ForegroundColor Green
} else {
    Write-Host "⚠️ Info.plist introuvable (normal si vous ne développez pas pour iOS)" -ForegroundColor Yellow
}

Write-Host ""

# Vérifier les fichiers Firebase
$googleServices = "android\app\google-services.json"
$googleServiceInfo = "ios\Runner\GoogleService-Info.plist"

$missingFiles = @()

if (-not (Test-Path $googleServices)) {
    Write-Host "⚠️ google-services.json manquant (Android)" -ForegroundColor Yellow
    $missingFiles += "google-services.json"
} else {
    Write-Host "✅ google-services.json trouvé" -ForegroundColor Green
}

if (-not (Test-Path $googleServiceInfo)) {
    Write-Host "⚠️ GoogleService-Info.plist manquant (iOS)" -ForegroundColor Yellow
    $missingFiles += "GoogleService-Info.plist"
} else {
    Write-Host "✅ GoogleService-Info.plist trouvé" -ForegroundColor Green
}

Write-Host ""

# Proposer de lancer flutterfire configure
if ($missingFiles.Count -gt 0) {
    Write-Host "🔧 Fichiers Firebase manquants détectés" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Pour configurer Firebase automatiquement, exécutez :" -ForegroundColor Cyan
    Write-Host "  flutterfire configure" -ForegroundColor White
    Write-Host ""
    $response = Read-Host "Voulez-vous lancer la configuration maintenant ? (O/N)"
    
    if ($response -eq "O" -or $response -eq "o" -or $response -eq "Y" -or $response -eq "y") {
        Write-Host ""
        Write-Host "🚀 Lancement de flutterfire configure..." -ForegroundColor Cyan
        Write-Host "Suivez les instructions à l'écran" -ForegroundColor Yellow
        Write-Host ""
        flutterfire configure
    } else {
        Write-Host ""
        Write-Host "📝 Configuration manuelle requise" -ForegroundColor Yellow
        Write-Host "Consultez GUIDE-CONFIGURATION-FIREBASE.md pour les instructions détaillées" -ForegroundColor Cyan
    }
} else {
    Write-Host "✅ Tous les fichiers Firebase sont présents" -ForegroundColor Green
    Write-Host ""
    Write-Host "Vérifiez que firebase_options.dart contient les bonnes valeurs" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "📚 Pour plus d'informations, consultez GUIDE-CONFIGURATION-FIREBASE.md" -ForegroundColor Cyan
Write-Host ""
