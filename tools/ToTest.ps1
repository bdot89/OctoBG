# Puts this OctoBG on the private test realm's client (C:\Games\DarkCore) and switches it on for the test account's
# characters. The copy that was there goes to Interface\AddOns\_Backups first. Deletes nothing; settings are kept.
#   powershell -ExecutionPolicy Bypass -File tools\ToTest.ps1
param([string]$Client = 'C:\Games\DarkCore', [string]$Account = 'TESTER')
$ErrorActionPreference = 'Stop'
$from = Split-Path $PSScriptRoot -Parent
$addons = Join-Path $Client 'Interface\AddOns'
$to = Join-Path $addons 'OctoBG'
if (-not (Test-Path $addons)) { throw "No game client at $Client" }
if ($from -eq $to) { throw 'Run this from the main copy, not from the test copy.' }

if (Test-Path $to) {
  $bak = Join-Path $addons ('_Backups\OctoBG-before-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
  robocopy $to $bak /E /XD .git /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -ge 8) { throw "Backup failed ($LASTEXITCODE)" }
  Write-Host "Old copy kept in $bak"
}
robocopy $from $to /E /XD .git /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Copy failed ($LASTEXITCODE)" }

# the same file for file?
$bad = 0
Get-ChildItem $from -Recurse -File | Where-Object { $_.FullName -notlike "$from\.git\*" } | ForEach-Object {
  $t = $to + $_.FullName.Substring($from.Length)
  if (-not (Test-Path $t) -or (Get-FileHash $_.FullName).Hash -ne (Get-FileHash $t).Hash) { $bad++; Write-Host "DIFFERS: $t" }
}
if ($bad) { throw "$bad files differ" }
Write-Host "OctoBG copied to $to"

# The game writes AddOns.txt when you log out, so a running game would undo the switch.
$running = @(Get-Process WoW -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path -like "$Client\*" }).Count -gt 0
$enc = [Text.Encoding]::GetEncoding(28591)   # keeps every other byte as it is
Get-ChildItem (Join-Path $Client "WTF\Account\$Account\*\*\AddOns.txt") -ErrorAction SilentlyContinue | ForEach-Object {
  $who = $_.Directory.Name
  $t = [IO.File]::ReadAllText($_.FullName, $enc)
  if ($t -match '(?m)^OctoBG: disabled') {
    if ($running) { Write-Host "${who}: OctoBG is off. The game is running: switch it on under AddOns at the character screen." }
    else {
      [IO.File]::WriteAllText($_.FullName, [regex]::Replace($t, '(?m)^OctoBG: disabled', 'OctoBG: enabled'), $enc)
      Write-Host "${who}: OctoBG switched on"
    }
  } else { Write-Host "${who}: OctoBG is on" }
}
if ($running) { Write-Host 'The game is running: /reload to load the new files.' }
exit 0
