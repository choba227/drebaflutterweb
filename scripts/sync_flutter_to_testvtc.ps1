# Synchronise l'app Flutter "Dreba Taxi VTC" vers le repo testvtc (copie miroir).
# Usage (PowerShell) :
#   .\scripts\sync_flutter_to_testvtc.ps1
# Option :
#   .\scripts\sync_flutter_to_testvtc.ps1 -TestvtcRoot "C:\chemin\vers\testvtc"

param(
  [string]$TestvtcRoot = "C:\Users\T460s\Documents\GitHub\testvtc"
)

$ErrorActionPreference = "Stop"
$src = Join-Path $PSScriptRoot "..\drebaflutter\Dreba Taxi VTC"
$dst = Join-Path $TestvtcRoot "drebaflutter\Dreba Taxi VTC"

if (-not (Test-Path $src)) {
  Write-Error "Source introuvable: $src"
}
New-Item -ItemType Directory -Force -Path (Split-Path $dst) | Out-Null

$excludeDirs = @(
  "build", ".dart_tool", ".gradle", "node_modules",
  ".flutter-plugins", ".flutter-plugins-dependencies",
  "ios\Flutter\ephemeral", "android\.gradle", "android\app\build"
)

$xd = $excludeDirs | ForEach-Object { "/XD"; $_ }

Write-Host "Sync: $src"
Write-Host "  -> $dst"

robocopy $src $dst /MIR /R:2 /W:2 /NFL /NDL /NJH /NJS `
  $xd `
  /XF "*.lock" ".packages"

# Docs racine drebaflutterweb utiles dans testvtc
$rootDocs = @(
  (Join-Path $PSScriptRoot "..\CONFIG-DOMAINES-WEB.md"),
  (Join-Path $PSScriptRoot "..\PROPOSITIONS-AMELIORATION-PRODUIT.md")
)
foreach ($doc in $rootDocs) {
  if (Test-Path $doc) {
    Copy-Item -Force $doc (Join-Path $TestvtcRoot (Split-Path $doc -Leaf))
    Write-Host "Doc: $(Split-Path $doc -Leaf)"
  }
}

$swSrc = Join-Path $PSScriptRoot "..\site-assets\sw.js"
if (Test-Path $swSrc) {
  Copy-Item -Force $swSrc (Join-Path $TestvtcRoot "sw.js")
  Write-Host "Site: sw.js -> testvtc racine"
}

Write-Host "Termine."
