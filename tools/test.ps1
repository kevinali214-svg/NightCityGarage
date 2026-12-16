# Night City Garage - test
# 1. compiles every Lua file in src\ with LuaJIT (the engine CET uses)
# 2. copies src\ to a temp folder and runs it in a mock CET (tools\mockcet.lua), once per profile:
#    full (every scenario checked), bare (missing game functions), chaos x5 (15% of game calls fail).
#    -Only <profile> runs just one of them.
# Exit code 0 = pass.
param([switch]$Quiet, [string]$Only = "")

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$src = Join-Path $root "src"
$luajit = Join-Path $env:LOCALAPPDATA "Programs\LuaJIT\bin\luajit.exe"
if (-not (Test-Path $luajit)) { Write-Host "LuaJIT not found at $luajit (winget install DEVCOM.LuaJIT)" -ForegroundColor Red; exit 2 }

$bad = 0
Get-ChildItem $src -Recurse -Filter *.lua | ForEach-Object {
    $out = & $luajit -e "local f,e=loadfile([[$($_.FullName)]]) if not f then print(e) os.exit(1) end"
    if ($LASTEXITCODE -ne 0) { Write-Host "COMPILE FAIL $out" -ForegroundColor Red; $bad++ }
}
if ($bad -gt 0) { exit 1 }
if (-not $Quiet) { Write-Host "Compile: all files OK" -ForegroundColor Green }

$runs = @(
    @{ profile = "full" }, @{ profile = "bare" },
    @{ profile = "chaos"; seed = 1 }, @{ profile = "chaos"; seed = 2 }, @{ profile = "chaos"; seed = 3 },
    @{ profile = "chaos"; seed = 4 }, @{ profile = "chaos"; seed = 5 }
)
if ($Only) { $runs = $runs | Where-Object { $_.profile -eq $Only } }

$failed = 0
foreach ($run in $runs) {
    $name = $run.profile + $(if ($run.seed) { " #" + $run.seed } else { "" })
    $stage = Join-Path $env:TEMP "vo-test-stage-$PID"
    Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $stage | Out-Null
    Copy-Item -Recurse (Join-Path $src "*") $stage
    Get-ChildItem $stage -Filter *.json | Remove-Item -Force    # never test against a dev's own config

    $env:VO_PROFILE = $run.profile
    $env:VO_SEED = "$($run.seed)"
    Push-Location $stage
    try {
        $output = & $luajit (Join-Path $PSScriptRoot "mockcet.lua") 2>&1
        $code = $LASTEXITCODE
    } finally {
        Pop-Location
        Remove-Item Env:VO_PROFILE, Env:VO_SEED -ErrorAction SilentlyContinue
        Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
    }
    if ($code -eq 0) {
        if (-not $Quiet) { $output | ForEach-Object { Write-Host "  $_" } }
        Write-Host "Mock run [$name]: PASS" -ForegroundColor Green
    } else {
        $output | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
        Write-Host "Mock run [$name]: FAIL" -ForegroundColor Red
        $failed++
    }
}
if ($failed -gt 0) { Write-Host "Mock run: FAIL ($failed of $($runs.Count) profiles)" -ForegroundColor Red; exit 1 }
Write-Host "Mock run: PASS ($($runs.Count) profiles)" -ForegroundColor Green
exit 0
