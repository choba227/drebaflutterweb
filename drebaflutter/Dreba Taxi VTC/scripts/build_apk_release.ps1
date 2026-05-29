# Build APK release - Dreba Taxi VTC
# Requires: Flutter SDK + Android SDK (Android Studio)
#
# Usage:
#   .\scripts\build_apk_release.ps1
#   .\scripts\build_apk_release.ps1 -FlutterRoot "C:\Users\T460s\Downloads\flutter" -AndroidSdk "C:\Users\T460s\AppData\Local\Android\Sdk"

param(
    [string]$FlutterRoot = $env:FLUTTER_ROOT,
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [switch]$Debug,
    [switch]$AcceptLicenses
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path $PSScriptRoot -Parent

if ([string]::IsNullOrWhiteSpace($FlutterRoot)) {
    $FlutterRoot = "C:\Users\T460s\Downloads\flutter"
}
$flutterBat = Join-Path $FlutterRoot "bin\flutter.bat"
if (-not (Test-Path $flutterBat)) {
    throw "Flutter not found: $flutterBat - use -FlutterRoot or set FLUTTER_ROOT."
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
    Write-Host "Android SDK not found." -ForegroundColor Red
    Write-Host "1) Install Android Studio: https://developer.android.com/studio" -ForegroundColor Yellow
    Write-Host "2) SDK Manager: Platform + Build-Tools + Platform-Tools" -ForegroundColor Yellow
    Write-Host '3) Retry: .\scripts\build_apk_release.ps1 -AndroidSdk "C:\path\to\Sdk"' -ForegroundColor Yellow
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

if ($AcceptLicenses) {
    Write-Host ">> flutter doctor --android-licenses" -ForegroundColor Cyan
    $yes = ("y`n" * 80) -join ""
    try {
        $yes | & $flutterBat doctor --android-licenses 2>&1 | Out-Host
    } catch {
        Write-Host "Licences non acceptees automatiquement (cmdline-tools manquant ?). Continuation du build..." -ForegroundColor Yellow
    }
}

$keyProps = Join-Path $ProjectRoot "android\key.properties"
if (-not $Debug -and -not (Test-Path $keyProps)) {
    Write-Host ""
    Write-Host "android/key.properties absent : APK release signe en mode DEBUG (tests locaux)." -ForegroundColor Yellow
    Write-Host "Pour le Play Store : android\CREER_KEYSTORE.bat puis copier key.properties.example -> key.properties" -ForegroundColor Yellow
    Write-Host ""
}

Set-Location $ProjectRoot
Write-Host ">> flutter pub get" -ForegroundColor Cyan
& $flutterBat pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$buildMode = if ($Debug) { "debug" } else { "release" }
Write-Host ">> flutter build apk --$buildMode" -ForegroundColor Cyan
& $flutterBat build apk "--$buildMode"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

$apkName = if ($Debug) { "app-debug.apk" } else { "app-release.apk" }
$apk = Join-Path $ProjectRoot "build\app\outputs\flutter-apk\$apkName"
if (Test-Path $apk) {
    Write-Host ""
    Write-Host "APK ready:" -ForegroundColor Green
    Write-Host "  $apk" -ForegroundColor Green
    $sizeMb = [math]::Round((Get-Item $apk).Length / 1MB, 2)
    Write-Host "  Size: $sizeMb MB" -ForegroundColor Green
} else {
    Write-Host "Build done. Check: build\app\outputs\flutter-apk\" -ForegroundColor Yellow
}
