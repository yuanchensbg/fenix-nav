# Lists GARMIN\Apps on the USB-connected watch (fresh enumeration).
$shell = New-Object -ComObject Shell.Application
$watch = $shell.NameSpace(17).Items() | Where-Object { $_.Name -match 'fenix|nix 8|garmin' } | Select-Object -First 1
$storage = $watch.GetFolder.Items() | Select-Object -First 1
$garmin = $storage.GetFolder.Items() | Where-Object { $_.Name -ieq 'GARMIN' }
$apps = $garmin.GetFolder.Items() | Where-Object { $_.Name -ieq 'Apps' }
$apps.GetFolder.Items() | ForEach-Object { '{0,-20} {1}' -f $_.Name, $_.Size }
