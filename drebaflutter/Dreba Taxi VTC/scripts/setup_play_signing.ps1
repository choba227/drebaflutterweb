# Cree upload-keystore.jks + android/key.properties pour Google Play.
#
#   .\scripts\setup_play_signing.ps1
#   .\scripts\setup_play_signing.ps1 -StorePassword "VotreMotDePasse"
#   .\scripts\setup_play_signing.ps1 -GeneratePassword

param(
    [string]$StorePassword = "",
    [string]$KeyAlias = "dreba",
    [switch]$GeneratePassword,
    [switch]$Force
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path $PSScriptRoot -Parent
$AndroidDir = Join-Path $ProjectRoot "android"
$KeystorePath = Join-Path $AndroidDir "upload-keystore.jks"
$KeyPropsPath = Join-Path $AndroidDir "key.properties"
$NotesPath = Join-Path $AndroidDir "PLAY_STORE_SIGNING_NOTES.local.txt"

function Find-Keytool {
    $cmd = Get-Command keytool -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        "$env:LOCALAPPDATA\Android\Sdk\jbr\bin\keytool.exe",
        "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe",
        "C:\Program Files\Microsoft\jdk-17.0.16.8-hotspot\bin\keytool.exe"
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { return $c }
    }
    throw "keytool introuvable. Installez le JDK ou Android Studio."
}

if ((Test-Path $KeystorePath) -and -not $Force) {
    Write-Host "Keystore deja present : $KeystorePath" -ForegroundColor Yellow
    if (-not (Test-Path $KeyPropsPath)) {
        Write-Host "key.properties manquant - recreez-le depuis key.properties.example" -ForegroundColor Yellow
    }
    exit 0
}

$keytool = Find-Keytool

if ($GeneratePassword -and [string]::IsNullOrWhiteSpace($StorePassword)) {
    $StorePassword = [System.Guid]::NewGuid().ToString("N").Substring(0, 12) + "Dr1!"
}

if ([string]::IsNullOrWhiteSpace($StorePassword)) {
    $secure = Read-Host "Mot de passe keystore (notez-le pour toujours)" -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try {
        $StorePassword = [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
    if ([string]::IsNullOrWhiteSpace($StorePassword)) {
        throw "Mot de passe vide."
    }
}

$dname = "CN=Dreba VTC, OU=Mobile, O=Dreba, L=Niamey, ST=Niamey, C=NE"
Write-Host ">> Creation keystore release..." -ForegroundColor Cyan
& $keytool -genkeypair -v `
    -keystore $KeystorePath `
    -storetype PKCS12 `
    -keyalg RSA `
    -keysize 2048 `
    -validity 10000 `
    -alias $KeyAlias `
    -storepass $StorePassword `
    -keypass $StorePassword `
    -dname $dname

if ($LASTEXITCODE -ne 0) { throw "Echec keytool (code $LASTEXITCODE)" }

$keyProps = "storePassword=$StorePassword`nkeyPassword=$StorePassword`nkeyAlias=$KeyAlias`nstoreFile=../upload-keystore.jks`n"
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($KeyPropsPath, $keyProps, $utf8NoBom)

Write-Host ">> Empreintes SHA (Firebase + Google Cloud) :" -ForegroundColor Cyan
& $keytool -list -v -keystore $KeystorePath -alias $KeyAlias -storepass $StorePassword -keypass $StorePassword

if ($GeneratePassword) {
    $date = Get-Date -Format "yyyy-MM-dd HH:mm"
    $notes = @(
        "Dreba VTC - signature Play Store (NE PAS COMMITTER)",
        "Date: $date",
        "Keystore: android/upload-keystore.jks",
        "Alias: $KeyAlias",
        "Mot de passe store/key: $StorePassword",
        "",
        "Sauvegardez ce fichier + upload-keystore.jks hors du depot Git.",
        "Ajoutez le SHA-1 dans Firebase (com.dreba.taxivtc) et restrictions Maps Android."
    ) -join "`n"
    Set-Content -Path $NotesPath -Value $notes -Encoding UTF8
    Write-Host ""
    Write-Host "Mot de passe enregistre dans :" -ForegroundColor Yellow
    Write-Host "  $NotesPath" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Signature release prete." -ForegroundColor Green
Write-Host "  $KeystorePath" -ForegroundColor Green
Write-Host "  $KeyPropsPath" -ForegroundColor Green
