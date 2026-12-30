# Runs the HL2: Sandbox Lua tests in the real game, on two maps, and writes
# hl2sb\lua_test_results.log. Exit code 0 only if every test passed.
#
# Run it from a copy in the game folder:   test_lua.cmd
# or from the repository:                  powershell -ExecutionPolicy Bypass -File scripts\hl2sb\test_lua.ps1 [-GameDir <folder>]
#
# The game is started windowed and driven by console commands sent to its window.
# Only the process started here is ever stopped.
# -Quiet keeps out of the way of someone using the computer: a small window off the
# screen, no mouse, and the focus is handed back.
param([string]$GameDir, [switch]$Quiet)

$ErrorActionPreference = 'Stop'

if (-not $GameDir) {
	if (Test-Path (Join-Path $PSScriptRoot 'hl2_launcher.exe')) { $GameDir = $PSScriptRoot }
	else { $GameDir = Join-Path $env:USERPROFILE 'Documents\hl2mp-mingw' }
}
$Mod = Join-Path $GameDir 'hl2sb'
$Launcher = Join-Path $GameDir 'hl2_launcher.exe'
$Log = Join-Path $Mod 'lua_debug.log'
$Results = Join-Path $Mod 'lua_test_results.log'
$TestDir = Join-Path $Mod 'lua\tests'
$Maps = [ordered]@{ map1 = 'dm_lockdown'; map2 = 'sb_field' }

if (-not (Test-Path $Launcher)) { Write-Host "No hl2_launcher.exe in $GameDir (use -GameDir)"; exit 2 }
if (Get-Process hl2_launcher -ErrorAction SilentlyContinue) { Write-Host 'hl2_launcher.exe is already running. Close the game first.'; exit 2 }

Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class Drive {
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc cb, IntPtr l);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll", CharSet=CharSet.Ansi)] static extern int GetClassNameA(IntPtr h, StringBuilder s, int n);
  [StructLayout(LayoutKind.Sequential)] struct CDS { public IntPtr dwData; public int cbData; public IntPtr lpData; }
  [DllImport("user32.dll")] static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, IntPtr w, ref CDS l, uint flags, uint ms, out IntPtr res);
  public static IntPtr Find(uint pid) {
    IntPtr found = IntPtr.Zero;
    EnumWindows(delegate(IntPtr h, IntPtr l) { uint p; GetWindowThreadProcessId(h, out p);
      if (p == pid) { var s = new StringBuilder(64); GetClassNameA(h, s, 64); if (s.ToString() == "Valve001") { found = h; return false; } }
      return true; }, IntPtr.Zero);
    return found;
  }
  public static bool Send(IntPtr h, string cmd) {
    var c = new CDS(); c.lpData = Marshal.StringToHGlobalAnsi(cmd); c.cbData = cmd.Length + 1; IntPtr res;
    var r = SendMessageTimeout(h, 0x4A, IntPtr.Zero, ref c, 2, 30000, out res);
    Marshal.FreeHGlobal(c.lpData);
    return r != IntPtr.Zero && res != IntPtr.Zero;
  }
}
'@

$report = New-Object System.Collections.Generic.List[string]
$script:passed = 0
$script:failed = 0
$script:skipped = 0

function Add-Result([bool]$ok, [string]$name, [string]$expected, [string]$actual) {
	if ($ok) { $script:passed++; $tag = 'PASS' } else { $script:failed++; $tag = 'FAIL' }
	$line = "$tag $name | expected: $expected | actual: $actual"
	$report.Add($line)
	if (-not $ok) { Write-Host $line }
}

function Get-LogLines {
	if (-not (Test-Path $Log)) { return @() }
	$stream = [System.IO.File]::Open($Log, 'Open', 'Read', 'ReadWrite, Delete')
	try { $text = (New-Object System.IO.StreamReader($stream)).ReadToEnd() } finally { $stream.Dispose() }
	return @($text -split "`r?`n" | Where-Object { $_ })
}

function Get-LineCount { return @(Get-LogLines).Count }

# Waits until a log line after line $from matches. False on timeout or if the game is gone.
function Wait-Log([string]$pattern, [int]$from, [int]$seconds) {
	$end = (Get-Date).AddSeconds($seconds)
	while ($true) {
		$lines = @(Get-LogLines)
		for ($i = $from; $i -lt $lines.Count; $i++) { if ($lines[$i] -match $pattern) { return $true } }
		if ($script:game.HasExited -or (Get-Date) -gt $end) { return $false }
		Start-Sleep -Milliseconds 250
	}
}

function Expect-Log([string]$name, [string]$pattern, [int]$from, [int]$seconds) {
	$ok = Wait-Log $pattern $from $seconds
	$seen = if ($ok) { 'found' } elseif ($script:game.HasExited) { 'the game exited' } else { "not seen in $seconds s" }
	Add-Result $ok $name "log line /$pattern/" $seen
	return $ok
}

function Send-Game([string]$command) {
	if ($script:game.HasExited) { throw "the game exited before: $command" }
	if (-not [Drive]::Send([Drive]::Find($script:game.Id), $command)) { throw "the game did not take: $command" }
	Start-Sleep -Milliseconds 200
}

# Files this run puts into the game folder; all of them are removed afterwards.
$temporary = @(
	(Join-Path $Mod 'lua\includes\modules\lua_test_module.lua'),
	(Join-Path $Mod 'lua\includes\modules\lua_test_bytecode.lua'),
	(Join-Path $TestDir '_bytecode.lua'),
	(Join-Path $Mod 'lua_test_outside.lua'),
	(Join-Path $TestDir '_scratch.txt')
)
# scripts that only exist during a run: broken ones and an addon
$temporaryFolders = @(
	(Join-Path $Mod 'lua\entities\lua_test_broken'),
	(Join-Path $Mod 'lua\weapons\lua_test_badweapon'),
	(Join-Path $Mod 'addons\lua_test_addon')
)
$scripts = @{
	'broken_entity.lua' = @('lua\entities\lua_test_broken\init.lua')
	'broken_weapon.lua' = @('lua\weapons\lua_test_badweapon\init.lua', 'lua\weapons\lua_test_badweapon\cl_init.lua')
	'addon_entity.lua' = @('addons\lua_test_addon\lua\entities\sent_lua_test_addon\init.lua', 'addons\lua_test_addon\lua\entities\sent_lua_test_addon\cl_init.lua', 'addons\lua_test_addon\outside.lua')
}

$script:game = $null
# the run changes saved settings (gamemode), put the player's back afterwards
$Config = Join-Path $Mod 'cfg\config.cfg'
$ConfigBackup = "$Config.luatest"
try {
	if (Test-Path $Config) { Copy-Item $Config $ConfigBackup -Force }
	$source = Join-Path $PSScriptRoot 'tests'
	New-Item -ItemType Directory -Force $TestDir | Out-Null
	if (Test-Path $source) { Copy-Item (Join-Path $source '*') $TestDir -Force }
	if (-not (Test-Path (Join-Path $TestDir 'manifest.txt'))) { throw "no test files in $source or $TestDir" }
	Copy-Item (Join-Path $TestDir 'module.lua') $temporary[0] -Force
	Copy-Item (Join-Path $TestDir 'outside.lua') $temporary[3] -Force
	foreach ($name in $scripts.Keys) {
		foreach ($target in $scripts[$name]) {
			$full = Join-Path $Mod $target
			New-Item -ItemType Directory -Force (Split-Path $full) | Out-Null
			Copy-Item (Join-Path $TestDir $name) $full -Force
		}
	}
	Remove-Item $Log, "$Log.old", $Results, $temporary[1], $temporary[2] -ErrorAction SilentlyContinue

	$arguments = @('-game', 'hl2sb', '-windowed', '-w', '1024', '-h', '768', '-condebug', '-novid')
	if ($Quiet) { $arguments = @('-game', 'hl2sb', '-windowed', '-w', '640', '-h', '480', '-condebug', '-novid', '-nomouse', '-x', '6000', '-y', '100') }
	$focused = [Drive]::GetForegroundWindow()
	$script:game = Start-Process -FilePath $Launcher -WorkingDirectory $GameDir -PassThru -ArgumentList $arguments -WindowStyle Hidden
	$null = $script:game.Handle

	if (-not (Expect-Log 'startup.client_ready' '\[client\] client ready' 0 90)) { throw 'the game did not start' }
	for ($i = 0; $i -lt 60 -and [Drive]::Find($script:game.Id) -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 500 }
	Start-Sleep -Seconds 4
	if ($Quiet) { $null = [Drive]::SetForegroundWindow($focused) }
	Send-Game 'lua_debug_log 1'
	Send-Game 'gamemode sandbox'

	$first = $true
	foreach ($phase in $Maps.Keys) {
		$map = $Maps[$phase]
		if (-not $first) {
			$from = Get-LineCount
			Send-Game 'disconnect'
			$null = Expect-Log "$phase.server_shutdown" '\[server\] state shutdown' $from 30
			$null = Expect-Log "$phase.client_shutdown" '\[client\] state shutdown' $from 30
		}
		$first = $false

		$from = Get-LineCount
		Send-Game "map $map"
		$loaded = (Expect-Log "$phase.server_in_game" '\[server\] client active:' $from 120) -and
			(Expect-Log "$phase.client_in_game" '\[client\] level loaded' $from 60)
		if (-not $loaded) { throw "$map did not load" }
		Start-Sleep -Seconds 2
		$null = Expect-Log "$phase.server_map_name" "\[server\] map $map" $from 1
		$null = Expect-Log "$phase.client_map_name" "\[client\] map .*$map" $from 1
		$null = Expect-Log "$phase.server_shared_script" '\[server\] print: hello from server' $from 1
		$null = Expect-Log "$phase.client_shared_script" '\[client\] print: hello from client' $from 1

		Send-Game "lua_dostring TEST_PHASE=`"$phase`""
		Send-Game "lua_dostring_cl TEST_PHASE=`"$phase`""

		# an error must be recorded, with a traceback, and must not stop later scripts
		$from = Get-LineCount
		Send-Game "lua_dostring error(`"boom_server_$phase`")"
		Send-Game "lua_dostring_cl error(`"boom_client_$phase`")"
		$null = Expect-Log "$phase.server_error_logged" "\[server\] error: .*boom_server_$phase" $from 10
		$null = Expect-Log "$phase.client_error_logged" "\[client\] error: .*boom_client_$phase" $from 10
		$null = Expect-Log "$phase.error_traceback" '\[(server|client)\] \t.*: in ' $from 2

		$from = Get-LineCount
		Send-Game 'lua_dofile tests/server.lua'
		$null = Expect-Log "$phase.server_suite_finished" "@@DONE\|$phase\|server\|base" $from 30

		$from = Get-LineCount
		Send-Game 'lua_dofile_cl tests/client.lua'
		$null = Expect-Log "$phase.client_suite_finished" "@@DONE\|$phase\|client\|base" $from 30

		# binding groups
		$from = Get-LineCount
		Send-Game 'lua_dofile tests/values.lua'
		Send-Game 'lua_dofile tests/values_server.lua'
		$null = Expect-Log "$phase.server_values_finished" "@@DONE\|$phase\|server\|values" $from 30
		$null = Expect-Log "$phase.server_engine_finished" "@@DONE\|$phase\|server\|engine" $from 30
		$from = Get-LineCount
		Send-Game 'lua_dofile_cl tests/values.lua'
		Send-Game 'lua_dofile_cl tests/values_client.lua'
		$null = Expect-Log "$phase.client_values_finished" "@@DONE\|$phase\|client\|values" $from 30
		$null = Expect-Log "$phase.client_engine_finished" "@@DONE\|$phase\|client\|engine" $from 30
		$from = Get-LineCount
		Send-Game 'luatest_server_cmd one two'
		Send-Game 'luatest_client_cmd three four'
		$null = Expect-Log "$phase.server_concommand" '\[server\] print: concommand ran luatest_server_cmd one two by player' $from 10
		$null = Expect-Log "$phase.client_concommand" '\[client\] print: concommand ran luatest_client_cmd three four by player' $from 10

		$from = Get-LineCount
		Send-Game 'lua_dofile tests/entities.lua'
		$null = Expect-Log "$phase.server_entities_finished" "@@DONE\|$phase\|server\|entities$" $from 30
		Start-Sleep -Seconds 1	# the removed prop is deleted at the end of a frame
		Send-Game 'lua_dofile tests/entities_after.lua'
		$null = Expect-Log "$phase.server_entities_after_finished" "@@DONE\|$phase\|server\|entities_after" $from 30
		$from = Get-LineCount
		Send-Game 'lua_dofile_cl tests/entities_client.lua'
		$null = Expect-Log "$phase.client_entities_finished" "@@DONE\|$phase\|client\|entities_client" $from 30

		$from = Get-LineCount
		Send-Game 'lua_dofile_cl tests/_bytecode.lua'
		$null = Expect-Log "$phase.cpp_dofile_refuses_bytecode" '\[client\] error: .*binary chunks are not allowed' $from 10
		Send-Game 'lua_dofile_cl ../lua_test_outside.lua'
		Send-Game 'lua_dofile_cl tests/client_after.lua'
		$null = Expect-Log "$phase.client_after_finished" "@@DONE\|$phase\|client\|after" $from 30

		$from = Get-LineCount
		Send-Game 'lua_dofile tests/gamemode.lua'
		$null = Expect-Log "$phase.server_gamemode_finished" "@@DONE\|$phase\|server\|gamemode" $from 30
		Send-Game 'lua_dofile_cl tests/gamemode_client.lua'
		Start-Sleep -Seconds 1
		Send-Game 'lua_dofile_cl tests/gamemode_client_after.lua'
		$null = Expect-Log "$phase.client_gamemode_finished" "@@DONE\|$phase\|client\|gamemode_client_after" $from 30

		# physgun and NPCs, once is enough
		if ($phase -eq 'map1') {
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/physgun_npc.lua'
			$null = Expect-Log "$phase.server_physgun_npc_finished" "@@DONE\|$phase\|server\|physgun_npc" $from 30
		}

		# VGUI bindings and the build menu, once is enough
		if ($phase -eq 'map1') {
			$from = Get-LineCount
			Send-Game 'lua_dofile_cl tests/vgui_client.lua'
			$null = Expect-Log "$phase.client_vgui_finished" "@@DONE\|$phase\|client\|vgui_client$" $from 30
			Start-Sleep -Seconds 1
			Send-Game '+buildmenu'
			Start-Sleep -Seconds 1
			$from = Get-LineCount
			Send-Game 'lua_dofile_cl tests/vgui_client_after.lua'
			$null = Expect-Log "$phase.client_vgui_after_finished" "@@DONE\|$phase\|client\|vgui_client_after" $from 30
			Send-Game '-buildmenu'

			# the Derma library and the example editor
			$from = Get-LineCount
			Send-Game 'lua_dofile_cl tests/derma_client.lua'
			$null = Expect-Log "$phase.client_derma_finished" "@@DONE\|$phase\|client\|derma_client$" $from 30
			Send-Game 'texteditor'
			Start-Sleep -Seconds 1
			$from = Get-LineCount
			Send-Game 'lua_dofile_cl tests/derma_client_after.lua'
			$null = Expect-Log "$phase.client_derma_after_finished" "@@DONE\|$phase\|client\|derma_client_after" $from 30

			# HTTP refusals and JSON: needs no network
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/http_common.lua'
			Send-Game 'lua_dofile_cl tests/http_common.lua'
			$null = Expect-Log "$phase.server_http_finished" "@@DONE\|$phase\|server\|http_common$" $from 30
			Start-Sleep -Seconds 8
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/http_common_after.lua'
			Send-Game 'lua_dofile_cl tests/http_common_after.lua'
			$null = Expect-Log "$phase.client_http_after_finished" "@@DONE\|$phase\|client\|http_common_after" $from 30

			# texts in the world and downloaded sounds
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/world.lua'
			Send-Game 'lua_dofile_cl tests/world_client.lua'
			$null = Expect-Log "$phase.server_world_finished" "@@DONE\|$phase\|server\|world$" $from 30
			$null = Expect-Log "$phase.client_world_finished" "@@DONE\|$phase\|client\|world_client" $from 30
		}

		# the sandbox spawn menu and tools, once is enough, on the open map
		if ($phase -eq 'map2') {
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/sandbox.lua'
			$null = Expect-Log "$phase.server_sandbox_finished" "@@DONE\|$phase\|server\|sandbox$" $from 30
			Start-Sleep -Seconds 1
			$from = Get-LineCount
			Send-Game 'lua_dofile_cl tests/sandbox_client.lua'
			$null = Expect-Log "$phase.client_sandbox_finished" "@@DONE\|$phase\|client\|sandbox_client$" $from 30
			Start-Sleep -Seconds 1
			$from = Get-LineCount
			Send-Game 'lua_dofile_cl tests/sandbox_client_after.lua'
			$null = Expect-Log "$phase.client_sandbox_after_finished" "@@DONE\|$phase\|client\|sandbox_client_after$" $from 30
			Send-Game 'lua_dofile tests/sandbox_after.lua'
			$null = Expect-Log "$phase.server_sandbox_after_finished" "@@DONE\|$phase\|server\|sandbox_after$" $from 30

			# faces: posed by the server, seen by the client, still held a moment later
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/face.lua'
			$null = Expect-Log "$phase.server_face_finished" "@@DONE\|$phase\|server\|face$" $from 30
			Start-Sleep -Seconds 1
			Send-Game 'lua_dofile_cl tests/face_client.lua'
			$null = Expect-Log "$phase.client_face_finished" "@@DONE\|$phase\|client\|face_client$" $from 30
			Send-Game 'lua_dofile tests/face_after.lua'
			$null = Expect-Log "$phase.server_face_after_finished" "@@DONE\|$phase\|server\|face_after$" $from 30

			# the tool gun: things are set up, left to move, then looked at
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/tools.lua'
			$null = Expect-Log "$phase.server_tools_finished" "@@DONE\|$phase\|server\|tools$" $from 30
			# the tool gun has to have been drawn
			Start-Sleep -Seconds 3
			Send-Game '+attack'
			# held: one press must still be one action
			Start-Sleep -Milliseconds 1200
			Send-Game '-attack'
			Start-Sleep -Seconds 3
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/tools_after.lua'
			Send-Game 'lua_dofile_cl tests/tools_client.lua'
			$null = Expect-Log "$phase.server_tools_after_finished" "@@DONE\|$phase\|server\|tools_after$" $from 30
			$null = Expect-Log "$phase.client_tools_finished" "@@DONE\|$phase\|client\|tools_client$" $from 30

			# powered things, with the key command held for a moment
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/powered.lua'
			$null = Expect-Log "$phase.server_powered_finished" "@@DONE\|$phase\|server\|powered$" $from 30
			Send-Game '+sb_thrust'
			Start-Sleep -Milliseconds 1200
			$from = Get-LineCount
			Send-Game 'lua_dofile tests/powered_after.lua'
			Send-Game '-sb_thrust'
			$null = Expect-Log "$phase.server_powered_after_finished" "@@DONE\|$phase\|server\|powered_after$" $from 30

			$from = Get-LineCount
			Send-Game 'lua_dofile tests/save.lua'
			$null = Expect-Log "$phase.server_save_finished" "@@DONE\|$phase\|server\|save$" $from 30

			# footsteps, the animation tool, the physgun on an NPC, remove everything
			function Invoke-Suite([string]$side, [string]$suite) {
				$from = Get-LineCount
				$command = if ($side -eq 'client') { 'lua_dofile_cl' } else { 'lua_dofile' }
				Send-Game "$command tests/$suite.lua"
				$null = Expect-Log "$phase.$($suite)_finished" "@@DONE\|$phase\|$side\|$suite`$" $from 30
			}
			Invoke-Suite server features
			Invoke-Suite server features_aim
			Start-Sleep -Seconds 2
			Send-Game '+attack'
			Start-Sleep -Seconds 1
			Invoke-Suite server features_held
			Start-Sleep -Seconds 2
			Invoke-Suite server features_lifted
			Send-Game '-attack'
			Start-Sleep -Seconds 4
			Invoke-Suite server features_after
			Start-Sleep -Seconds 1
			Invoke-Suite server features_removed
			Start-Sleep -Seconds 2
			Invoke-Suite client features_client
			Start-Sleep -Seconds 2
			Invoke-Suite client features_client_after
			Invoke-Suite server features_again
			Start-Sleep -Seconds 2
			Send-Game '+attack'
			Start-Sleep -Seconds 1
			Invoke-Suite server features_gone
			Send-Game '-attack'
			Invoke-Suite server features_death_aim
			Start-Sleep -Seconds 2
			Send-Game '+attack'
			Start-Sleep -Seconds 1
			Invoke-Suite server features_death_held
			Send-Game 'kill'
			Start-Sleep -Seconds 1
			Send-Game '-attack'
			Invoke-Suite server features_death

			# the Props tab and its models; the box needs a moment to fall
			Start-Sleep -Seconds 3
			Invoke-Suite server proplists
			Start-Sleep -Seconds 3
			Invoke-Suite server proplists_after
			Invoke-Suite client proplists_client

			# the physgun on an effect
			Invoke-Suite server physeffect
			Start-Sleep -Seconds 2
			Send-Game '+attack'
			Start-Sleep -Seconds 1
			Invoke-Suite server physeffect_held
			Start-Sleep -Seconds 1
			Invoke-Suite client physeffect_client
			Send-Game '-attack'
			Start-Sleep -Seconds 1
			Invoke-Suite server physeffect_after
			Start-Sleep -Seconds 1
			Invoke-Suite client physeffect_away

			# the physgun on a ragdoll's head
			Invoke-Suite server fixes_ragdoll
			Start-Sleep -Seconds 4
			Invoke-Suite server fixes_ragdoll_aim
			Send-Game '+attack'
			Start-Sleep -Seconds 2
			Invoke-Suite server fixes_ragdoll_held
			Invoke-Suite client fixes_ragdoll_client
			Send-Game '-attack'
			Start-Sleep -Seconds 1

			# player models: two changes at once, then one that does not exist
			Send-Game 'cl_playermodel models/humans/group03/male_02.mdl'
			Send-Game 'cl_playermodel models/humans/group03/female_01.mdl'
			Start-Sleep -Seconds 2
			Invoke-Suite server fixes_model
			Send-Game 'cl_playermodel models/player/no_such.mdl'
			Start-Sleep -Seconds 2
			Invoke-Suite server fixes_model_refused
			Send-Game 'cl_playermodel models/player/combine_soldier.mdl'

			# friendly fire, NPC weapons, the AI switch
			Invoke-Suite server fixes_npc
			Start-Sleep -Seconds 6
			Invoke-Suite server fixes_npc_after
		}

		# scripted entities and weapons; the objects stay for the map change
		Send-Game 'sv_cheats 1'
		Send-Game 'ent_create prop_example'
		Start-Sleep -Seconds 1
		$from = Get-LineCount
		Send-Game 'lua_dofile tests/scripted.lua'
		$null = Expect-Log "$phase.server_scripted_finished" "@@DONE\|$phase\|server\|scripted$" $from 30
		Start-Sleep -Seconds 2
		Send-Game '+attack'
		Start-Sleep -Milliseconds 400
		Send-Game '-attack'
		Start-Sleep -Seconds 1
		$from = Get-LineCount
		Send-Game 'lua_dofile tests/scripted_fired.lua'
		Send-Game 'lua_dofile_cl tests/scripted_client.lua'
		$null = Expect-Log "$phase.server_fired_finished" "@@DONE\|$phase\|server\|scripted_fired" $from 30
		$null = Expect-Log "$phase.client_scripted_finished" "@@DONE\|$phase\|client\|scripted_client" $from 30
		$lines = @(Get-LogLines)
		$serverClip = @($lines[$from..($lines.Count - 1)] | Where-Object { $_ -match '\[server\] print: CLIP (\d+)' } | ForEach-Object { $Matches[1] })
		$clientClip = @($lines[$from..($lines.Count - 1)] | Where-Object { $_ -match '\[client\] print: CLIENTCLIP (\d+)' } | ForEach-Object { $Matches[1] })
		Add-Result ("$serverClip" -ne '' -and "$serverClip" -eq "$clientClip") "$phase.clip_agrees" 'server and client clip equal' "server $serverClip client $clientClip"
		Send-Game '+reload'
		Start-Sleep -Milliseconds 300
		Send-Game '-reload'
		# the .357 takes 3.5 s of game time, which lags in a window without focus
		Start-Sleep -Seconds 5
		$from = Get-LineCount
		Send-Game 'lua_dofile tests/scripted_reload.lua'
		$null = Expect-Log "$phase.server_reload_finished" "@@DONE\|$phase\|server\|scripted_reload" $from 30
		Start-Sleep -Seconds 4
		Send-Game 'lua_dofile tests/scripted_pickup.lua'
		Start-Sleep -Seconds 2
		$from = Get-LineCount
		Send-Game 'lua_dofile tests/scripted_after.lua'
		$null = Expect-Log "$phase.server_scripted_after_finished" "@@DONE\|$phase\|server\|scripted_after" $from 30

		# sbnet, ENT:OnRemove and the sb_extras module, once is enough
		if ($phase -eq 'map1') {
			function Invoke-Test([string]$side, [string]$suite, [double]$wait = 0.5) {
				$from = Get-LineCount
				$command = if ($side -eq 'client') { 'lua_dofile_cl' } else { 'lua_dofile' }
				Send-Game "$command tests/$suite.lua"
				$null = Expect-Log "$phase.$($suite)_finished" "@@DONE\|$phase\|$side\|$suite`$" $from 30
				Start-Sleep -Seconds $wait
			}
			Invoke-Test client net_client
			# 200 KB to the client, then 100 KB back
			Invoke-Test server net 6
			Invoke-Test client net_client_after 5
			Invoke-Test server net_after

			Invoke-Test server onremove 2
			Invoke-Test client onremove_client
			Invoke-Test server onremove_remove 1
			Invoke-Test server onremove_after
			Invoke-Test client onremove_client_after

			Invoke-Test server extras
			Invoke-Test client extras_client 1
			Invoke-Test client extras_client_after
			# past the ten seconds of the sound limit the tests before used up
			Start-Sleep -Seconds 11
			Invoke-Test server extras_speak 12
			Invoke-Test server extras_after
		}
	}

	# the other gamemode, from the next map on
	$from = Get-LineCount
	Send-Game 'disconnect'
	$null = Expect-Log 'dm.server_shutdown' '\[server\] state shutdown' $from 30
	$from = Get-LineCount
	Send-Game 'gamemode deathmatch'
	Send-Game "map $($Maps.map1)"
	$loaded = (Expect-Log 'dm.server_in_game' '\[server\] client active:' $from 120) -and
		(Expect-Log 'dm.client_in_game' '\[client\] level loaded' $from 60)
	if (-not $loaded) { throw 'the deathmatch map did not load' }
	Start-Sleep -Seconds 2
	Send-Game 'lua_dostring TEST_PHASE="dm"'
	Send-Game 'lua_dostring_cl TEST_PHASE="dm"'
	$from = Get-LineCount
	Send-Game 'lua_dofile tests/gamemode_dm.lua'
	Send-Game 'lua_dofile_cl tests/gamemode_dm.lua'
	$null = Expect-Log 'dm.server_finished' '@@DONE\|dm\|server\|gamemode_dm' $from 30
	$null = Expect-Log 'dm.client_finished' '@@DONE\|dm\|client\|gamemode_dm' $from 30
	Send-Game 'gamemode sandbox'

	$from = Get-LineCount
	Send-Game 'quit'
	$null = Expect-Log 'quit.server_shutdown' '\[server\] state shutdown' $from 30
	$null = Expect-Log 'quit.client_shutdown' '\[client\] state shutdown' $from 30
	if ($script:game.WaitForExit(30000)) {
		Add-Result ($script:game.ExitCode -eq 0) 'quit.exit_code' '0' ('0x{0:X8}' -f $script:game.ExitCode)
	} else {
		Add-Result $false 'quit.exit_code' '0' 'the game did not exit'
	}
}
catch {
	Add-Result $false 'runner' 'run to completion' "$($_.Exception.Message)"
}
finally {
	if ($script:game -and -not $script:game.HasExited) { Stop-Process -Id $script:game.Id -Force }

	try {
		$lines = @(Get-LogLines)

		# every test in the manifest has to have reported, on every map it belongs to
		$seen = @{}
		foreach ($line in $lines) {
			if ($line -match '\[(server|client)\] print: @@T\|([^|]*)\|([^|]*)\|([^|]*)\|(PASS|FAIL|SKIP)\|([^|]*)\|(.*)$') {
				$key = "$($Matches[2]) $($Matches[3]) $($Matches[4])"
				$ok = $Matches[5] -ne 'FAIL' -and $Matches[1] -eq $Matches[3]
				$skip = $ok -and $Matches[5] -eq 'SKIP'
				if (-not $seen.ContainsKey($key) -or -not $ok) { $seen[$key] = @($ok, $Matches[6], $Matches[7], $skip) }
			}
		}
		$expectedKeys = @{}
		foreach ($entry in Get-Content (Join-Path $TestDir 'manifest.txt')) {
			if (-not $entry.Trim() -or $entry.StartsWith('#')) { continue }
			$side, $suite, $name, $only = $entry.Trim() -split '\s+'
			$phases = if ($only -eq 'dm') { @('dm') } else { @($Maps.Keys) }
			foreach ($phase in $phases) {
				if ($only -and $only -ne $phase) { continue }
				$key = "$phase $side $name"
				$expectedKeys[$key] = $true
				if ($seen.ContainsKey($key) -and $seen[$key][3]) { $script:skipped++; $report.Add("SKIP $($key.Replace(' ', '.'))") }
				elseif ($seen.ContainsKey($key)) { Add-Result $seen[$key][0] $key.Replace(' ', '.') $seen[$key][1] $seen[$key][2] }
				else { Add-Result $false $key.Replace(' ', '.') 'a result line' 'none' }
			}
		}
		foreach ($key in $seen.Keys) {
			if (-not $expectedKeys.ContainsKey($key)) { Add-Result $false $key.Replace(' ', '.') 'listed in manifest.txt' 'not listed' }
		}

		# errors other than the ones the tests provoke on purpose
		$provoked = 'boom_(server|client)_map|binary chunks are not allowed|access denied|boom_script|boom in (client )?OnRemove'
		$unexpected = @($lines | Where-Object { $_ -match '\] (error: |PANIC)' -and $_ -notmatch $provoked })
		$shown = if ($unexpected.Count) { $unexpected -join ' // ' } else { 'none' }
		Add-Result ($unexpected.Count -eq 0) 'log.no_unexpected_errors' 'none' $shown

		# hook.lua warns about failing hooks and gamemode functions. Expected: the one
		# the tests add
		$warnings = @($lines | Where-Object { $_ -match '\] warning: ' -and $_ -notmatch 'boom_hook' })
		$shown = if ($warnings.Count) { $warnings -join ' // ' } else { 'none' }
		Add-Result ($warnings.Count -eq 0) 'log.no_unexpected_warnings' 'none' $shown

		$malformed = @($lines | Where-Object { $_ -notmatch '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(\.\d+)? \[(server|client|gameui)\] ' })
		Add-Result ($lines.Count -gt 0 -and $malformed.Count -eq 0) 'log.line_format' 'timestamp and side on every line' "$($lines.Count) lines, $($malformed.Count) malformed"
	}
	catch {
		Add-Result $false 'runner.results' 'results read' "$($_.Exception.Message)"
	}

	if (Test-Path $ConfigBackup) { Move-Item $ConfigBackup $Config -Force }
	foreach ($file in $temporary) { Remove-Item $file -ErrorAction SilentlyContinue }
	foreach ($folder in $temporaryFolders) { Remove-Item $folder -Recurse -Force -ErrorAction SilentlyContinue }

	$summary = "SUMMARY: $($script:passed) passed, $($script:failed) failed, $($script:skipped) skipped - " + $(if ($script:failed) { 'FAILED' } else { 'OK' })
	$header = "HL2: Sandbox Lua tests, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), maps: $($Maps.Values -join ', ')"
	@($header) + $report + $summary | Set-Content -Path $Results -Encoding UTF8
	Write-Host $summary
	Write-Host "Results: $Results"
	Write-Host "Lua log: $Log"
}
exit $(if ($script:failed -or -not $script:passed) { 1 } else { 0 })
