# Copies FenixNav.prg to a USB-connected Garmin watch (MTP device) into GARMIN\Apps.
param([string]$Model = 'fenix 8 - 47mm und 51mm (AMOLED)')
$ErrorActionPreference = 'Stop'
$src = Join-Path (Split-Path $PSScriptRoot -Parent) "Uhr-Dateien\$Model\FenixNav.prg"
if (-not (Test-Path $src)) { throw "Datei nicht gefunden: $src" }

$shell = New-Object -ComObject Shell.Application
$pc = $shell.NameSpace(17)   # "Dieser PC"
$watch = $pc.Items() | Where-Object { $_.Name -match 'fenix|nix 8|garmin' } | Select-Object -First 1
if (-not $watch) { throw 'Keine Garmin-Uhr gefunden - ist sie per USB angeschlossen?' }
Write-Host "Uhr gefunden: $($watch.Name)"

function Get-Sub($folder, $name) {
    $it = $folder.Items() | Where-Object { $_.Name -ieq $name } | Select-Object -First 1
    if (-not $it) { throw "Ordner '$name' nicht gefunden in $($folder.Title)" }
    return $it.GetFolder
}
$storage = $watch.GetFolder.Items() | Select-Object -First 1   # "Internal Storage"
$apps = Get-Sub (Get-Sub $storage.GetFolder 'GARMIN') 'Apps'

Write-Host "Kopiere $src -> $($watch.Name)\...\GARMIN\Apps ..."
$apps.CopyHere($src, 16)   # 16 = answer "yes" to prompts (overwrite)
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 1
    if ($apps.Items() | Where-Object { $_.Name -like 'FenixNav*' }) {
        Write-Host 'FERTIG - FenixNav.prg liegt auf der Uhr. Uhr jetzt abstecken.' -ForegroundColor Green
        exit 0
    }
}
throw 'Kopieren hat nicht geklappt (Zeitlimit).'
