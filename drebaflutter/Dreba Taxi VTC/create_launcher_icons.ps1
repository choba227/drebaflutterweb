$resDir = "android\app\src\main\res"
$iconSource = "assets\icons\Logo_dreba.png"

# Create mipmap directories
$densityFolders = @("mipmap-mdpi", "mipmap-hdpi", "mipmap-xhdpi", "mipmap-xxhdpi", "mipmap-xxxhdpi")

foreach ($folder in $densityFolders) {
    $fullPath = Join-Path $resDir $folder
    if (-not (Test-Path $fullPath)) {
        New-Item -ItemType Directory -Path $fullPath -Force | Out-Null
        Write-Host "Created: $fullPath"
    }
    
    $iconPath = Join-Path $fullPath "ic_launcher.png"
    if (Test-Path $iconSource) {
        Copy-Item $iconSource $iconPath -Force
        Write-Host "Copied icon to: $iconPath"
    } else {
        Write-Host "ERROR: Icon source not found: $iconSource"
    }
}

Write-Host "`nIcon creation completed!"
