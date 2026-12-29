# Copies scripts\hl2sb\content (the sandbox Lua kept in the repository) into the
# game folder's hl2sb. A file that was changed there since the last install is
# left alone and reported; -Force overwrites it.
param([string]$GameDir = (Join-Path $env:USERPROFILE 'Documents\hl2mp-mingw'), [switch]$Force)

$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'content'
$mod = Join-Path $GameDir 'hl2sb'
if (-not (Test-Path $mod)) { Write-Host "No hl2sb folder in $GameDir"; exit 2 }

# what was installed last time: "hash relative\path"
$record = Join-Path $mod 'content_installed.txt'
$installed = @{}
if (Test-Path $record) {
	foreach ($line in Get-Content $record) { $hash, $path = $line -split ' ', 2; $installed[$path] = $hash }
}

$copied = 0; $skipped = 0
foreach ($file in Get-ChildItem $source -Recurse -File) {
	$relative = $file.FullName.Substring($source.Length + 1)
	$target = Join-Path $mod $relative
	$new = (Get-FileHash $file.FullName).Hash
	if (Test-Path $target) {
		$old = (Get-FileHash $target).Hash
		if ($old -ne $new -and $installed[$relative] -and $old -ne $installed[$relative] -and -not $Force) {
			Write-Host "changed in the game folder, not overwritten: $relative"
			$skipped++
			continue
		}
	}
	New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
	Copy-Item $file.FullName $target -Force
	$installed[$relative] = $new
	$copied++
}
$installed.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Value) $($_.Name)" } | Set-Content $record -Encoding UTF8
Write-Host "$copied files installed, $skipped left alone"

Copy-Item (Join-Path $PSScriptRoot 'dedicated_server.cmd') $GameDir -Force

# the footstep sounds, the tool models and the other models of the GMod 9 pack,
# if it is there
& (Join-Path $PSScriptRoot 'install_gmod9_sounds.ps1') -GameDir $GameDir
& (Join-Path $PSScriptRoot 'install_gmod9_assets.ps1') -GameDir $GameDir
& (Join-Path $PSScriptRoot 'install_gmod9_content.ps1') -GameDir $GameDir
