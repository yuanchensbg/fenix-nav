# Builds the watch app.  .\tools\build.ps1 [-Device fenix847mm] [-Run]
#   -Run   starts the Connect IQ simulator and loads the app
#   -Test  builds test.jungle (demo starts by itself, views switch every 8 s)
param([string]$Device = 'fenix847mm', [switch]$Run, [switch]$Test,
      [string]$Key = "$env:USERPROFILE\Garmin\developer_key.der")
$ErrorActionPreference = 'Stop'
$sdk = (Get-Content (Join-Path $env:APPDATA 'Garmin\ConnectIQ\current-sdk.cfg') -Raw).Trim()
$bin = Join-Path $sdk 'bin'
$root = Split-Path $PSScriptRoot -Parent
$jungle = if ($Test) { 'test.jungle' } else { 'monkey.jungle' }
$suffix = if ($Test) { '-test' } else { '' }
$out = Join-Path $root "watch\bin\FenixNav-$Device$suffix.prg"
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null

& (Join-Path $bin 'monkeyc.bat') -f (Join-Path $root "watch\$jungle") -d $Device -o $out -y $Key -w
if ($LASTEXITCODE -ne 0) { Write-Host 'BUILD FAILED' -ForegroundColor Red; exit 1 }
Write-Host "BUILD OK: $out" -ForegroundColor Green

if ($Run) {
    # monkeydo cannot handle spaces in the path (OneDrive folder) - load a copy from a plain folder
    $sim = Join-Path $env:USERPROFILE 'Garmin\sim'
    New-Item -ItemType Directory -Force $sim | Out-Null
    $prg = Join-Path $sim 'FenixNav.prg'
    Copy-Item $out $prg -Force
    if (-not (Get-Process simulator -ErrorAction SilentlyContinue)) {
        Start-Process (Join-Path $bin 'simulator.exe')
        Start-Sleep -Seconds 8
    }
    Push-Location $sim
    & (Join-Path $bin 'monkeydo.bat') FenixNav.prg $Device
    Pop-Location
}
