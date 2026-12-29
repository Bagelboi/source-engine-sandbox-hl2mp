# Copies the Counter-Strike footstep sounds of the GMod 9 pack in the game
# folder (gmod9\_content\cstrike) to hl2sb\sound\sb_footsteps, where the
# sandbox takes them from. Without the pack HL2's own steps play. The sounds are
# not part of the repository.
param([string]$GameDir = (Join-Path $env:USERPROFILE 'Documents\hl2mp-mingw'))

$ErrorActionPreference = 'Stop'
$from = Join-Path $GameDir 'gmod9\_content\cstrike\sound\player\footsteps'
$mod = Join-Path $GameDir 'hl2sb'
if (-not (Test-Path $mod)) { Write-Host "No hl2sb folder in $GameDir"; exit 2 }
if (-not (Test-Path $from)) { Write-Host 'No GMod 9 footstep sounds: HL2 sounds are used'; exit 0 }
$to = Join-Path $mod 'sound\sb_footsteps'
New-Item -ItemType Directory -Force $to | Out-Null
$files = @(Get-ChildItem $from -Filter *.wav)
$files | Copy-Item -Destination $to -Force
Write-Host "$($files.Count) footstep sounds installed"
