# One-step release:  powershell -NoProfile -ExecutionPolicy Bypass -File tools\release.ps1 -Notes "what changed"
#   1. raises the app version (x.y.Z+1) in watch\manifest.xml (skip with -NoBump)
#   2. builds the Connect IQ store package dist\FenixNav.iq (all fenix 8 models)
#   3. commits, tags and pushes to GitHub, creates a GitHub release with FenixNav.iq
# The newest package is then always at:
#   https://github.com/yuanchensbg/fenix-nav/releases/latest/download/FenixNav.iq
param([string]$Notes = '', [switch]$NoBump, [switch]$NoPush,
      [string]$Key = "$env:USERPROFILE\Garmin\developer_key.der",
      [string]$Account = 'yuanchensbg', [string]$Repo = 'yuanchensbg/fenix-nav')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$sdk = (Get-Content (Join-Path $env:APPDATA 'Garmin\ConnectIQ\current-sdk.cfg') -Raw).Trim()
$monkeyc = Join-Path $sdk 'bin\monkeyc.bat'
$manifest = Join-Path $root 'watch\manifest.xml'
$utf8 = New-Object System.Text.UTF8Encoding($false)

# 1. version
$xml = [IO.File]::ReadAllText($manifest)
$m = [regex]::Match($xml, 'version="(\d+)\.(\d+)\.(\d+)"')
if (-not $m.Success) { throw 'No version="x.y.z" in manifest.xml' }
$ver = '{0}.{1}.{2}' -f $m.Groups[1].Value, $m.Groups[2].Value, $m.Groups[3].Value
if (-not $NoBump) {
    $ver = '{0}.{1}.{2}' -f $m.Groups[1].Value, $m.Groups[2].Value, ([int]$m.Groups[3].Value + 1)
    $xml = $xml.Substring(0, $m.Index) + ('version="' + $ver + '"') + $xml.Substring($m.Index + $m.Length)
    [IO.File]::WriteAllText($manifest, $xml, $utf8)
}
Write-Host "Version $ver" -ForegroundColor Cyan

# 2. store package
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$iq = Join-Path $dist 'FenixNav.iq'
& $monkeyc -e -r -w -f (Join-Path $root 'watch\monkey.jungle') -o $iq -y $Key
if ($LASTEXITCODE -ne 0) { Write-Host 'BUILD FAILED' -ForegroundColor Red; exit 1 }
Write-Host "Package: $iq" -ForegroundColor Green
if ($NoPush) { exit 0 }

# 3. GitHub
if (-not $Notes) { $Notes = "Fenix Nav $ver" }
Push-Location $root
try {
    gh auth switch --user $Account | Out-Null
    git add -A
    git commit -m "release: v$ver - $Notes" | Out-Null
    git tag "v$ver"
    git push -q origin HEAD
    git push -q origin "v$ver"
    gh release create "v$ver" $iq --repo $Repo --title "Fenix Nav $ver" --notes $Notes | Out-Null
} finally {
    gh auth switch --user yuanchenacn | Out-Null
    Pop-Location
}
Write-Host ''
Write-Host 'Fertig. Jetzt am iPhone:' -ForegroundColor Green
Write-Host "  1. Datei laden:  https://github.com/$Repo/releases/latest/download/FenixNav.iq"
Write-Host '  2. Hochladen:    https://apps-developer.garmin.com  (Fenix Nav > Neue Version hochladen)'
Write-Host '  3. Im Dashboard bei Fenix Nav: Download > Geraet bestaetigen > Erlauben (installiert beim naechsten Sync)'
