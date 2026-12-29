# Lets hl2sb use the models of a local Garry's Mod 9 pack (and the Counter-Strike
# content in it): the spawn menu then shows the categories that need them.
# Nothing is copied. hl2sb\mounted\<name>\models and \materials become links
# (NTFS junctions) to folders of the pack, and the game searches those after all
# of its own content, so nothing of the game is overridden. Scripts, Lua and
# settings of the pack are not linked. Its old copies of Half-Life 2 are left out.
# -Remove takes the links away again (the pack is not touched).
param(
	[string]$GameDir = (Join-Path $env:USERPROFILE 'Documents\hl2mp-mingw'),
	[string]$Pack = (Join-Path $GameDir 'gmod9'),
	[switch]$Remove
)

$ErrorActionPreference = 'Stop'
$mod = Join-Path $GameDir 'hl2sb'
if (-not (Test-Path $mod)) { Write-Host "No hl2sb folder in $GameDir"; exit 2 }
$mounted = Join-Path $mod 'mounted'

# name in hl2sb\mounted (searched in this order) = folder of the pack
$sources = [ordered]@{
	'1_gmod9' = ''                       # Garry's own, PHX among them
	'2_cstrike' = '_content\cstrike'     # Counter-Strike: Source
	'3_gmod9new' = '_content\new'
	'4_modcache' = 'mods\-modcache'      # more of PHX
}

function Remove-Link([string]$path) {
	$item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
	# only the link: Delete() on a junction leaves what it points to
	if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $item.Delete() }
}

if ($Remove) {
	foreach ($name in $sources.Keys) {
		foreach ($sub in 'models', 'materials') { Remove-Link (Join-Path $mounted "$name\$sub") }
		$folder = Join-Path $mounted $name
		if ((Test-Path $folder) -and -not (Get-ChildItem $folder -Force)) { [IO.Directory]::Delete($folder) }
	}
	Write-Host 'the links to the pack are removed'
	exit 0
}

if (-not (Test-Path $Pack)) {
	Write-Host "No Garry's Mod 9 pack at $Pack : only the game's own models (-Pack <folder> if it is elsewhere)"
	exit 0
}

$linked = 0
foreach ($name in $sources.Keys) {
	$root = if ($sources[$name]) { Join-Path $Pack $sources[$name] } else { $Pack }
	foreach ($sub in 'models', 'materials') {
		$from = Join-Path $root $sub
		if (-not (Test-Path $from)) { continue }
		$link = Join-Path $mounted "$name\$sub"
		Remove-Link $link
		if (Test-Path $link) { Write-Host "not a link, left alone: $link"; continue }
		New-Item -ItemType Directory -Force (Split-Path $link) | Out-Null
		New-Item -ItemType Junction -Path $link -Target $from | Out-Null
		$linked++
	}
}
Write-Host "$linked folders of the pack linked into $mounted"
