# Install Android SDK Command-line Tools for Flutter
# Run: powershell -ExecutionPolicy Bypass -File install_android_cmdline_tools.ps1

$sdk = "C:\Users\T460s\AppData\Local\Android\Sdk"
$log = Join-Path $PSScriptRoot "install_cmdline_tools_log.txt"

"=== $(Get-Date) ===" | Out-File $log
"SDK path: $sdk" | Out-File $log -Append

if (Test-Path "$sdk\cmdline-tools\latest\bin\sdkmanager.bat") {
    "cmdline-tools already installed." | Out-File $log -Append
    exit 0
}

$zip = Join-Path $env:TEMP "commandlinetools-win-latest.zip"
$extract = Join-Path $env:TEMP "cmdline-tools-extract"

try {
    "Downloading..." | Out-File $log -Append
    Invoke-WebRequest -Uri "https://dl.google.com/android/repository/commandlinetools-win-13114758_latest.zip" -OutFile $zip -UseBasicParsing
    "Downloaded: $((Get-Item $zip).Length) bytes" | Out-File $log -Append

    if (Test-Path $extract) { Remove-Item $extract -Recurse -Force }
    Expand-Archive -Path $zip -DestinationPath $extract -Force
    "Extracted." | Out-File $log -Append

    $inner = Get-ChildItem $extract -Directory | Select-Object -First 1
    "Inner folder: $($inner.Name)" | Out-File $log -Append

    if ($inner.Name -eq "cmdline-tools") {
        Move-Item "$extract\cmdline-tools" "$sdk\" -Force
        "Moved cmdline-tools to SDK." | Out-File $log -Append
    } else {
        New-Item -ItemType Directory "$sdk\cmdline-tools\latest" -Force | Out-Null
        Copy-Item "$($inner.FullName)\*" "$sdk\cmdline-tools\latest\" -Recurse -Force
        "Copied to cmdline-tools\latest." | Out-File $log -Append
    }

    Remove-Item $zip -Force -ErrorAction SilentlyContinue
    Remove-Item $extract -Recurse -Force -ErrorAction SilentlyContinue
    "Done. sdkmanager: $(Test-Path $sdk\cmdline-tools\latest\bin\sdkmanager.bat)" | Out-File $log -Append
} catch {
    "Error: $_" | Out-File $log -Append
    exit 1
}
