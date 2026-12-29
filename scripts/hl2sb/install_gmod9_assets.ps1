# Copies the few Garry's Mod 9 assets the hl2sb tools use from a copy of the
# pack into the game folder's hl2sb. The files are not ours and are not kept in
# the repository: without them the mod falls back to Half-Life 2 models.
# A file already there that differs, and was not put there by this script, is
# left alone and reported; -Force overwrites it.
param(
	[string]$GameDir = (Join-Path $env:USERPROFILE 'Documents\hl2mp-mingw'),
	[string]$Pack = (Join-Path $GameDir 'gmod9'),
	[switch]$Force
)

$ErrorActionPreference = 'Stop'
$mod = Join-Path $GameDir 'hl2sb'
if (-not (Test-Path $mod)) { Write-Host "No hl2sb folder in $GameDir"; exit 2 }
if (-not (Test-Path $Pack)) {
	Write-Host "The Garry's Mod 9 pack is missing: $Pack"
	Write-Host "Nothing copied. Pass -Pack <folder of the pack>. The tools keep their Half-Life 2 models."
	exit 2
}

function Get-ModelFiles([string]$name, [switch]$Physics) {
	$ext = 'mdl', 'vvd', 'dx80.vtx', 'dx90.vtx', 'sw.vtx'
	if ($Physics) { $ext += 'phy' }
	foreach ($e in $ext) { "models\$name.$e" }
}
function Get-Materials([string]$folder, [string[]]$files) {
	foreach ($f in $files) { "materials\models\$folder\$f" }
}

# Each group: the folder of the pack it comes from (the path below that folder is
# the path below hl2sb), and its files. Which part of the pack:
$groups = @(
	# Garry's own (top-level models\): the tool gun, the thruster, the buttons
	@{ From = ''; Files = @(
		Get-ModelFiles 'weapons\v_toolgun'
		Get-ModelFiles 'weapons\w_toolgun' -Physics
		Get-ModelFiles 'dav0r\thruster' -Physics
		Get-ModelFiles 'dav0r\buttons\button' -Physics
		Get-ModelFiles 'dav0r\buttons\switch' -Physics
	) }
	# Garry's own, kept under _content\new\: the materials of those models.
	# The tool gun's hands are Half-Life 2's and need nothing from the pack.
	@{ From = '_content\new'; Files = @(
		Get-Materials 'weapons\v_toolgun' @(
			'toolgun.vmt', 'toolgun.vtf', 'toolgun_mask.vtf', 'toolgun_exp.vtf',
			'toolgun2.vmt', 'toolgun2.vtf', 'toolgun2_mask.vtf',
			'toolgun3.vmt', 'toolgun3.vtf', 'toolgun3_mask.vtf', 'toolgun3_exp.vtf',
			'screen.vmt', 'screen_bg.vtf')
		Get-Materials 'dav0r' @('thruster.vmt', 'thruster.vtf', 'button.vmt', 'button.vtf', 'switch.vmt', 'switch.vtf')
	) }
	# Counter-Strike (_content\cstrike\): the planted C4, used for dynamite
	@{ From = '_content\cstrike'; Files = @(
		Get-ModelFiles 'weapons\w_c4_planted' -Physics
		Get-Materials 'weapons\w_models\w_c4' @('w_c4.vmt', 'w_c4.vtf')
	) }
)

# what this script installed before: "hash relative\path"
$record = Join-Path $mod 'gmod9_assets_installed.txt'
$installed = @{}
if (Test-Path $record) {
	foreach ($line in Get-Content $record) { $hash, $path = $line -split ' ', 2; $installed[$path] = $hash }
}

$copied = 0; $same = 0; $skipped = 0; $missing = 0
foreach ($group in $groups) {
	$root = if ($group.From) { Join-Path $Pack $group.From } else { $Pack }
	foreach ($relative in $group.Files) {
		$source = Join-Path $root $relative
		$target = Join-Path $mod $relative
		if (-not (Test-Path $source)) {
			Write-Host "missing in the pack: $source"
			$missing++
			continue
		}
		$new = (Get-FileHash $source).Hash
		if (Test-Path $target) {
			$old = (Get-FileHash $target).Hash
			# identical and not ours: somebody else's file, not recorded
			if ($old -eq $new) { $same++; continue }
			if ($old -ne $installed[$relative] -and -not $Force) {
				Write-Host "already there and different, not overwritten: $relative"
				$skipped++
				continue
			}
		}
		New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
		Copy-Item $source $target -Force
		$installed[$relative] = $new
		$copied++
	}
}
$installed.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Value) $($_.Name)" } | Set-Content $record -Encoding UTF8
Write-Host "$copied files copied, $same already there, $skipped left alone, $missing missing"
if ($missing -or $skipped) { exit 1 }
