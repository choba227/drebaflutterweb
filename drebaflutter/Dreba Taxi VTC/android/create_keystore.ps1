# Script pour créer le keystore de signature release Dréba VTC.
# Double-cliquez sur ce fichier OU en PowerShell : cd "Dreba Taxi VTC" puis .\android\create_keystore.ps1
# La fenêtre reste ouverte à la fin : lisez le message puis appuyez sur Entrée.

$androidDir = $PSScriptRoot
$keystorePath = Join-Path $androidDir "upload-keystore.jks"

Write-Host ""
Write-Host "=== Dréba VTC - Creation du keystore ===" -ForegroundColor Cyan
Write-Host ""

if (Test-Path $keystorePath) {
    Write-Host "Le keystore existe déjà : $keystorePath" -ForegroundColor Yellow
    Write-Host "Supprimez-le ou utilisez un autre nom si vous voulez en recréer un."
    Write-Host ""
    Read-Host "Appuyez sur Entree pour fermer cette fenetre"
    exit 0
}

# Vérifier que keytool existe (fourni avec le JDK)
$keytool = Get-Command keytool -ErrorAction SilentlyContinue
if (-not $keytool) {
    Write-Host "ERREUR : keytool introuvable." -ForegroundColor Red
    Write-Host "Installez le JDK (Java) ou ajoutez le dossier bin du JDK au PATH." -ForegroundColor Yellow
    Write-Host "Exemple : C:\Program Files\Android\Android Studio\jbr\bin contient keytool.exe" -ForegroundColor Gray
    Write-Host ""
    Read-Host "Appuyez sur Entree pour fermer cette fenetre"
    exit 1
}

Write-Host "Keytool trouve. Creation du keystore..." -ForegroundColor Green
Write-Host "Vous allez devoir saisir :" -ForegroundColor Gray
Write-Host "  - Un mot de passe (2 fois) : choisissez-en un et NOTEZ-LE" -ForegroundColor Gray
Write-Host "  - Nom, Organisation, Ville, etc. (vous pouvez mettre Dréba / votre nom)" -ForegroundColor Gray
Write-Host ""

& keytool -genkey -v -keystore $keystorePath -keyalg RSA -keysize 2048 -validity 10000 -alias dreba

if ($LASTEXITCODE -eq 0) {
    Write-Host ""
    Write-Host "*** Keystore cree avec succes ***" -ForegroundColor Green
    Write-Host "Fichier : $keystorePath" -ForegroundColor Gray
    Write-Host ""
    Write-Host "Prochaines etapes :" -ForegroundColor Cyan
    Write-Host "  1. Copiez le fichier android\key.properties.example et renommez la copie en key.properties"
    Write-Host "  2. Ouvrez android\key.properties et remplacez storePassword et keyPassword par le mot de passe que vous venez de choisir"
    Write-Host "  3. Dans un terminal : flutter build appbundle --release"
    Write-Host ""
    Write-Host "Ne committez JAMAIS key.properties ni upload-keystore.jks !" -ForegroundColor Red
} else {
    Write-Host ""
    Write-Host "Erreur lors de la creation du keystore (code $LASTEXITCODE)." -ForegroundColor Red
}

Write-Host ""
Read-Host "Appuyez sur Entree pour fermer cette fenetre"
