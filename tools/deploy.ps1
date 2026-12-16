# Night City Garage - deploy
# Tests src\, then copies it into the game's CET mods folder. The player's own files there (config.json,
# vehicles.json, stations.json, CET's db.sqlite3 and logs) are never touched.
# The mod was called Vehicle Overhaul before 0.1.0 was released: an old mods\VehicleOverhaul folder hands its
# player files to the new folder and is then removed, so the two never load at once.
# After a deploy press "Reload All Mods" in CET (or restart the game).
#   -SkipTests   deploy without running the tests (not recommended)
param([switch]$SkipTests)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$src = Join-Path $root "src"
$game = if ($env:CYBERPUNK_PATH) { $env:CYBERPUNK_PATH } else { "C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077" }
$mod = Join-Path $game "bin\x64\plugins\cyber_engine_tweaks\mods\NightCityGarage"
$stamp = Get-Date -Format "HH:mm:ss"

if (-not $SkipTests) {
    & (Join-Path $PSScriptRoot "test.ps1") -Quiet
    if ($LASTEXITCODE -ne 0) { Write-Host "[$stamp] NOT deployed: tests failed." -ForegroundColor Red; exit 1 }
}

New-Item -ItemType Directory -Force $mod | Out-Null

# Move over from the old name. Only files the new folder does not have yet are copied.
$old = Join-Path $game "bin\x64\plugins\cyber_engine_tweaks\mods\VehicleOverhaul"
if (Test-Path $old) {
    foreach ($name in @("config.json", "vehicles.json", "stations.json")) {
        $from = Join-Path $old $name
        $to = Join-Path $mod $name
        if ((Test-Path $from) -and -not (Test-Path $to)) {
            Copy-Item $from $to
            Write-Host "[$stamp] Kept $name from the old VehicleOverhaul folder" -ForegroundColor Cyan
        }
    }
    # The init.lua goes first: without it CET will not load the old folder, even if the rest is locked.
    Remove-Item (Join-Path $old "init.lua") -Force -ErrorAction SilentlyContinue
    try {
        Remove-Item -Recurse -Force $old -ErrorAction Stop
        Write-Host "[$stamp] Removed the old VehicleOverhaul folder" -ForegroundColor Cyan
    } catch {
        Write-Host "[$stamp] Old VehicleOverhaul folder partly in use (the game holds its log); its init.lua is gone," -ForegroundColor Yellow
        Write-Host "         so it no longer loads. Delete the folder after closing the game." -ForegroundColor Yellow
    }
}

# Mirror src, but keep the player's own files in the game folder.
robocopy $src $mod /MIR /XF config.json config.bak.json config.bad.json config.tmp.json vehicles.json vehicles.bak.json vehicles.tmp.json stations.json db.sqlite3 *.log /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { Write-Host "[$stamp] Copy failed (robocopy $LASTEXITCODE)" -ForegroundColor Red; exit 1 }

Write-Host "[$stamp] Deployed to $mod" -ForegroundColor Green
Write-Host "         If the game is running, press 'Reload All Mods' in CET." -ForegroundColor Yellow
exit 0
