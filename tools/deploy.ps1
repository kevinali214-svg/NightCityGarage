# Vehicle Overhaul - deploy
# Tests src\, then copies it into the game's CET mods folder. config.json and vehicles.json in the game
# folder are never touched. After a deploy press "Reload All Mods" in CET (or restart the game).
#   -SkipTests   deploy without running the tests (not recommended)
param([switch]$SkipTests)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$src = Join-Path $root "src"
$game = if ($env:CYBERPUNK_PATH) { $env:CYBERPUNK_PATH } else { "C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077" }
$mod = Join-Path $game "bin\x64\plugins\cyber_engine_tweaks\mods\VehicleOverhaul"
$stamp = Get-Date -Format "HH:mm:ss"

if (-not $SkipTests) {
    & (Join-Path $PSScriptRoot "test.ps1") -Quiet
    if ($LASTEXITCODE -ne 0) { Write-Host "[$stamp] NOT deployed: tests failed." -ForegroundColor Red; exit 1 }
}

New-Item -ItemType Directory -Force $mod | Out-Null
# Mirror src, but keep the player's own files in the game folder.
robocopy $src $mod /MIR /XF config.json config.bak.json config.bad.json config.tmp.json vehicles.json vehicles.bak.json vehicles.tmp.json stations.json *.log /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { Write-Host "[$stamp] Copy failed (robocopy $LASTEXITCODE)" -ForegroundColor Red; exit 1 }

Write-Host "[$stamp] Deployed to $mod" -ForegroundColor Green
Write-Host "         If the game is running, press 'Reload All Mods' in CET." -ForegroundColor Yellow
exit 0
