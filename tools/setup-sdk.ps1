# Downloads the Connect IQ SDK and the fenix 8 device files without the GUI SDK Manager.
# Uses the open-source connect-iq-sdk-manager CLI (github.com/lindell/connect-iq-sdk-manager-cli).
param([string]$Cli = "$env:USERPROFILE\Garmin\ciq-cli\connect-iq-sdk-manager.exe")
$ErrorActionPreference = 'Stop'
$ciq = Join-Path $env:APPDATA 'Garmin\ConnectIQ'
foreach ($d in 'Sdks', 'Devices', 'Fonts') { New-Item -ItemType Directory -Force (Join-Path $ciq $d) | Out-Null }
$manifest = Join-Path $PSScriptRoot '..\watch\manifest.xml'

Write-Host '1/4  Lizenz (bereits im SDK Manager akzeptiert) ...' -ForegroundColor Cyan
$hash = ((Get-Content (Join-Path $ciq 'sdkmanager-config.ini')) -match '^agreement-hash=') -replace '^agreement-hash=', ''
if ($hash) { & $Cli agreement accept --agreement-hash=$hash } else { & $Cli agreement accept }

Write-Host '2/4  Garmin-Anmeldung - es oeffnet sich der Browser, bitte dort anmelden ...' -ForegroundColor Cyan
& $Cli login
if ($LASTEXITCODE -ne 0) { throw 'Anmeldung fehlgeschlagen' }

Write-Host '3/4  Neuestes SDK laden ...' -ForegroundColor Cyan
& $Cli sdk set '>=8.0.0'
if ($LASTEXITCODE -ne 0) { throw 'SDK-Download fehlgeschlagen' }

Write-Host '4/4  fenix-8-Geraete und Schriften laden ...' -ForegroundColor Cyan
& $Cli device download --manifest=$manifest --include-fonts
if ($LASTEXITCODE -ne 0) { throw 'Geraete-Download fehlgeschlagen' }

Write-Host ''
Write-Host ('FERTIG. SDK: ' + (& $Cli sdk current-path)) -ForegroundColor Green
