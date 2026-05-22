# Build APK release — Dréba Taxi VTC
# Prérequis : Flutter SDK + Android SDK (Android Studio ou cmdline-tools)
#
# Usage :
#   .\scripts\build_apk_release.ps1
#   .\scripts\build_apk_release.ps1 -FlutterRoot "C:\Users\T460s\Downloads\flutter" -AndroidSdk "C:\Users\T460s\AppData\Local\Android\Sdk"

param(
    [string]$FlutterRoot = $env:FLUTTER_ROOT,
    [string]$AndroidSdk = $env:ANDROID_HOME
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path $PSScriptRoot -Parent

if ([string]::IsNullOrWhiteSpace($FlutterRoot)) {
    $FlutterRoot = "C:\Users\T460s\Downloads\flutter"
}
$flutterBat = Join-Path $FlutterRoot "bin\flutter.bat"
if (-not (Test-Path $flutterBat)) {
    throw "Flutter introuvable : $flutterBat — passez -FlutterRoot ou définissez FLUTTER_ROOT."
}

if ([string]::IsNullOrWhiteSpace($AndroidSdk)) {
    $candidates = @(
        "$env:LOCALAPPDATA\Android\Sdk",
        "$env:USERPROFILE\AppData\Local\Android\Sdk",
        "C:\Android\Sdk"
    )
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c "platform-tools\adb.exe")) {
            $AndroidSdk = $c
            break
        }
    }
}
if ([string]::IsNullOrWhiteSpace($AndroidSdk) -or -not (Test-Path $AndroidSdk)) {
    Write-Host ""
    Write-Host "Android SDK introuvable." -ForegroundColor Red
    Write-Host "1) Installez Android Studio : https://developer.android.com/studio" -ForegroundColor Yellow
    Write-Host "2) SDK Manager : Android SDK Platform + Build-Tools + Platform-Tools" -ForegroundColor Yellow
    Write-Host "3) Relancez avec : .\scripts\build_apk_release.ps1 -AndroidSdk `"C:\chemin\vers\Sdk`"" -ForegroundColor Yellow
    Write-Host ""
    & $flutterBat doctor
    exit 1
}

$env:ANDROID_HOME = $AndroidSdk
$env:ANDROID_SDK_ROOT = $AndroidSdk
& $flutterBat config --android-sdk $AndroidSdk | Out-Null

$localProps = Join-Path $ProjectRoot "android\local.properties"
$sdkDirLine = "sdk.dir=$($AndroidSdk -replace '\\','\\')"
if (Test-Path $localProps) {
    $content = Get-Content $localProps -Raw
    if ($content -match 'sdk\.dir=') {
        $content = $content -replace 'sdk\.dir=.*', $sdkDirLine
    } else {
        $content = $content.TrimEnd() + "`n" + $sdkDirLine + "`n"
    }
    Set-Content -Path $localProps -Value $content -NoNewline
} else {
    Set-Content -Path $localProps -Value $sdkDirLine
}

Set-Location $ProjectRoot
Write-Host ">> flutter pub get" -ForegroundColor Cyan
& $flutterBat pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host ">> flutter build apk --release" -ForegroundColor Cyan
& $flutterBat build apk --release
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$apk = Join-Path $ProjectRoot "build\app\outputs\flutter-apk\app-release.apk"
if (Test-Path $apk) {
    Write-Host ""
    Write-Host "APK généré :" -ForegroundColor Green
    Write-Host "  $apk" -ForegroundColor Green
    Write-Host "  Taille : $([math]::Round((Get-Item $apk).Length / 1MB, 2)) Mo" -ForegroundColor Green
} else {
    Write-Host "Build terminé ; vérifiez build\app\outputs\flutter-apk\" -ForegroundColor Yellow
}
