# Night City Garage - package a release
# Runs the tests, then builds dist\NightCityGarage-<version>.zip laid out for mod managers and manual
# installs: unpack into the game folder and the files land in
#   bin\x64\plugins\cyber_engine_tweaks\mods\NightCityGarage\
# The zip never contains a config, saved vehicle state or logs.
param([switch]$SkipTests)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$src = Join-Path $root "src"

if (-not $SkipTests) {
    & (Join-Path $PSScriptRoot "test.ps1") -Quiet
    if ($LASTEXITCODE -ne 0) { Write-Host "NOT packaged: tests failed." -ForegroundColor Red; exit 1 }
}

$init = Get-Content (Join-Path $src "init.lua") -Raw
if ($init -notmatch 'VERSION\s*=\s*"([0-9][0-9A-Za-z\.\-]*)"') { Write-Host "VERSION not found in init.lua" -ForegroundColor Red; exit 1 }
$version = $Matches[1]

$dist = Join-Path $root "dist"
$stage = Join-Path $dist "stage"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
$mod = Join-Path $stage "bin\x64\plugins\cyber_engine_tweaks\mods\NightCityGarage"
New-Item -ItemType Directory -Force $mod | Out-Null
robocopy $src $mod /E /XF config*.json vehicles*.json stations*.json *.log /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { Write-Host "Copy failed (robocopy $LASTEXITCODE)" -ForegroundColor Red; exit 1 }
Copy-Item (Join-Path $root "LICENSE") (Join-Path $mod "LICENSE")
Copy-Item (Join-Path $root "README.md") (Join-Path $mod "README.md")

$bad = Get-ChildItem $stage -Recurse -File | Where-Object { $_.Name -match '^(config|vehicles|stations)(\..*)?\.json$' -or $_.Extension -eq ".log" }
if ($bad) { Write-Host "Refusing to package: $($bad.FullName -join ', ')" -ForegroundColor Red; exit 1 }

$zip = Join-Path $dist "NightCityGarage-$version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
# Entries use forward slashes as the zip format requires; Compress-Archive writes backslashes on
# Windows PowerShell 5.1, which some mod managers and Linux extractors mishandle.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$stageFull = (Resolve-Path $stage).Path.TrimEnd('\') + '\'
$archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
try {
    Get-ChildItem $stage -Recurse -File | Sort-Object FullName | ForEach-Object {
        $entry = $_.FullName.Substring($stageFull.Length).Replace('\', '/')
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $_.FullName, $entry, 'Optimal')
    }
} finally { $archive.Dispose() }
Remove-Item -Recurse -Force $stage
Write-Host "Packaged $zip ($([math]::Round((Get-Item $zip).Length / 1KB)) KB)" -ForegroundColor Green
exit 0
