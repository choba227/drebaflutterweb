# Script pour importer les skills restants depuis %USERPROFILE%\.cursor\skills
# Exécuter dans PowerShell : .\.cursor\skills\IMPORTER_SKILLS_RESTANTS.ps1

$src = "$env:USERPROFILE\.cursor\skills"
$dst = Join-Path $PSScriptRoot ".."
$names = @(
    "expert-ecommerce",
    "expert-machine-learning",
    "expert-securite-informatique",
    "expert-ventes-b2b",
    "financial-management-mastermind",
    "growth-hacker-expert",
    "product-manager-strategique",
    "redacteur-technique-professionnel",
    "stratege-marketing-digital"
)
foreach ($name in $names) {
    $from = Join-Path $src $name
    $to = Join-Path $dst $name
    if (Test-Path (Join-Path $from "SKILL.md")) {
        New-Item -ItemType Directory -Path $to -Force | Out-Null
        Copy-Item (Join-Path $from "SKILL.md") (Join-Path $to "SKILL.md") -Force
        Write-Host "OK: $name"
    } else {
        Write-Host "Skip (not found): $name"
    }
}
Write-Host "Terminé."
