# Two players: hosts a sandbox game, joins it with a second copy of the game over
# 127.0.0.1 and checks what the second player can and cannot do. Both windows are
# small and off the screen. Writes hl2sb\mp_test_results.log; exit code 0 only
# if every check passed.
#
# From the repository:  powershell -ExecutionPolicy Bypass -File scripts\hl2sb\test_mp.ps1 [-GameDir <folder>]
# -GuestWithoutModule: with sb_extras installed, the second game starts without it
#
# Close the game first. Only the two processes started here are ever stopped.
param([string]$GameDir, [switch]$GuestWithoutModule)

$ErrorActionPreference = 'Stop'
if (-not $GameDir) { $GameDir = Join-Path $env:USERPROFILE 'Documents\hl2mp-mingw' }
$Mod = Join-Path $GameDir 'hl2sb'
$Launcher = Join-Path $GameDir 'hl2_launcher.exe'
$HostLog = Join-Path $Mod 'mp_host.log'
$ClientLog = Join-Path $Mod 'mp_client.log'
$Results = Join-Path $Mod 'mp_test_results.log'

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

function Get-Text([string]$file) {
	if (-not (Test-Path $file)) { return '' }
	$stream = [System.IO.File]::Open($file, 'Open', 'Read', 'ReadWrite, Delete')
	try { return (New-Object System.IO.StreamReader($stream)).ReadToEnd() } finally { $stream.Dispose() }
}

# Waits until the log matches past character $from. Throws after $seconds.
function Wait-Text([string]$file, [string]$pattern, [int]$from, [int]$seconds) {
	$end = (Get-Date).AddSeconds($seconds)
	while ($true) {
		$text = Get-Text $file
		if ($text.Length -gt $from) {
			$m = [regex]::Match($text.Substring($from), $pattern)
			if ($m.Success) { return $m }
		}
		if ((Get-Date) -gt $end) { throw "not seen in $file in $seconds s: $pattern" }
		Start-Sleep -Milliseconds 250
	}
}

# $command must have no ';' outside quotes: the console would cut it there
function Send-To($game, [string]$command, [double]$wait = 0.5) {
	$game.Refresh()
	if ($game.HasExited) { throw "a game exited before: $command" }
	if (-not [Drive]::Send([Drive]::Find($game.Id), $command)) { throw "a game did not take: $command" }
	Start-Sleep -Seconds $wait
}
function Send-Host([string]$command, [double]$wait = 0.5) { Send-To $script:server $command $wait }
function Send-Guest([string]$command, [double]$wait = 0.5) { Send-To $script:client $command $wait }
function Test-Host([string]$name, [string]$condition, [string]$detail = "''") { Send-Host "lua_dostring MPT.check('$name', $condition, $detail)" }
# the request the build menu makes
function Send-Menu([string]$words, [double]$wait = 1.5) { Send-Guest "lua_dostring_cl engine.RequestSandbox($words)" $wait }
function Send-Click([string]$button) { Send-Guest "+$button" 0.8; Send-Guest "-$button" 1 }

function Start-Game([string[]]$extra) {
	$focused = [Drive]::GetForegroundWindow()
	$arguments = @('-game', 'hl2sb', '-windowed', '-w', '640', '-h', '480', '-console', '-novid', '-nomouse', '-multirun', '-y', '100') + $extra
	$game = Start-Process -FilePath $Launcher -WorkingDirectory $GameDir -PassThru -ArgumentList $arguments -WindowStyle Hidden
	$null = $game.Handle
	for ($i = 0; $i -lt 120 -and [Drive]::Find($game.Id) -eq [IntPtr]::Zero; $i++) { Start-Sleep -Milliseconds 500 }
	Start-Sleep -Seconds 6
	$null = [Drive]::SetForegroundWindow($focused)
	return $game
}

function Join-Host {
	$from = (Get-Text $ClientLog).Length
	Send-Guest 'connect 127.0.0.1:27015'
	$null = Wait-Text $ClientLog 'hello from client' $from 90
	Start-Sleep -Seconds 5
	Send-Guest 'lua_dofile_cl tests/mp_client.lua'
}

function Get-Position([string]$name, [string]$of) {
	$from = (Get-Text $HostLog).Length
	Send-Host "lua_dostring MPT.pos('$name', $of)"
	$m = Wait-Text $HostLog "MPTPOS\|$name\|(-?\d+)\|(-?\d+)\|(-?\d+)" $from 15
	return "$($m.Groups[1].Value), $($m.Groups[2].Value), $($m.Groups[3].Value)"
}

# every check below has to report
$Expected = 'join.client', 'join.server', 'join.replicated', 'spawn.prop', 'spawn.npc', 'see.guests_prop', 'see.hosts_prop',
	'tool.weld', 'tool.undo', 'physgun.prop', 'physgun.effect', 'anim.list', 'bot.limit_per_player', 'bot.undo_own_only',
	'refused.lua', 'refused.commands', 'refused.cheats', 'refused.cleanup', 'leave.things_stay', 'rejoin.undo_nothing',
	'map.client', 'map.spawn', 'close.client_menu',
	'net.down', 'net.up', 'net.forged', 'net.refused', 'net.flood', 'net.still', 'net.log', 'onremove.client',
	'extras.sound', 'extras.sound_off', 'extras.speech', 'extras.level'

$script:server = $null
$script:client = $null
$problem = $null
$Config = Join-Path $Mod 'cfg\config.cfg'
$ConfigBackup = "$Config.mptest"
try {
	if (Test-Path $Config) { Copy-Item $Config $ConfigBackup -Force }
	$TestDir = Join-Path $Mod 'lua\tests'
	New-Item -ItemType Directory -Force $TestDir | Out-Null
	Copy-Item (Join-Path $PSScriptRoot 'tests\mp_*.lua') $TestDir -Force
	Remove-Item $HostLog, $ClientLog, $Results -ErrorAction SilentlyContinue

	$script:server = Start-Game @('-x', '6000', '+con_logfile', 'mp_host.log')
	Send-Host 'gamemode sandbox'
	# no "maxplayers": the sandbox's default has to leave room for friends
	Send-Host 'map sb_field'
	$null = Wait-Text $HostLog 'connected' 0 120
	Start-Sleep -Seconds 5
	Send-Host 'lua_dofile tests/mp_server.lua'
	# else 127.0.0.1 means "this process" to the engine
	Send-Host 'net_usesocketsforloopback 1'

	$Module = Join-Path $Mod 'bin\sb_extras.dll'
	$HasModule = Test-Path $Module
	# the host has loaded it by now; a loaded DLL can be renamed
	if ($GuestWithoutModule -and $HasModule) { Move-Item $Module "$Module.off" -Force }

	$script:client = Start-Game @('-x', '7000', '-port', '27016', '-clientport', '27006', '+con_logfile', 'mp_client.log')
	Send-Guest 'net_usesocketsforloopback 1'
	# a value the client can only have from the server
	Send-Host 'sb_gmod9_toolgun 0'
	Join-Host
	Send-Guest "lua_dostring_cl MPT.joined('join.client')"
	Send-Guest "lua_dostring_cl MPT.check('join.replicated', cvar.FindVar('sb_gmod9_toolgun'):GetString() == '0')"
	Send-Host 'sb_gmod9_toolgun 1'
	Test-Host 'join.server' 'MPT.guest() ~= nil and MPT.guest():IsAlive() and SB.Owner(MPT.guest()) ~= SB.Owner(MPT.host())'

	# spawning, and each sees what the other made
	Send-Host 'lua_dostring MPT.place()' 1
	Send-Host 'lua_dostring MPT.look(MPT.guest(), 35, -90)'
	Send-Menu "'spawn','prop','crate'"
	Send-Host 'lua_dostring MPT.look(MPT.guest(), 35, -45)'
	Send-Menu "'spawn','prop','crate'"
	Test-Host 'spawn.prop' "MPT.count(MPT.guest(), 'prop') == 2" "MPT.count(MPT.guest())"
	Send-Host 'lua_dostring MPT.look(MPT.host(), 35, 90)'
	Send-Host 'hl2sb_menu spawn prop melon' 3
	$at = Get-Position 'mine' "MPT.newest(MPT.guest(), 'prop')"
	Send-Guest "lua_dostring_cl MPT.see('see.guests_prop', $at)"
	$at = Get-Position 'his' "MPT.newest(MPT.host(), 'prop')"
	Send-Guest "lua_dostring_cl MPT.see('see.hosts_prop', $at)"

	# the tool gun, clicked by the guest: weld the two crates, then undo
	Send-Menu "'give','weapon_toolgun'" 3
	Send-Menu "'tool','weld'"
	Send-Host "lua_dostring MPT.lookat(MPT.guest(), MPT.things(MPT.guest(), 'prop')[1].ent:WorldSpaceCenter())" 1
	Send-Click 'attack'
	Send-Host "lua_dostring MPT.lookat(MPT.guest(), MPT.things(MPT.guest(), 'prop')[2].ent:WorldSpaceCenter())" 1
	Send-Click 'attack'
	Test-Host 'tool.weld' "MPT.count(MPT.guest(), 'weld') == 1"
	Send-Guest 'undo' 2
	Test-Host 'tool.undo' "MPT.count(MPT.guest(), 'weld') == 0 and MPT.count(MPT.guest(), 'prop') == 2"

	# the physgun, on a prop and on a model without physics that is an effect
	Send-Menu "'give','weapon_physgun'" 3
	Send-Host "lua_dostring MPT.prop = MPT.newest(MPT.guest(), 'prop') MPT.from = MPT.prop:GetAbsOrigin() MPT.lookat(MPT.guest(), MPT.prop:WorldSpaceCenter())" 1
	Send-Guest '+attack' 1.5
	Send-Host 'lua_dostring MPT.look(MPT.guest(), -15, -20)' 2
	Test-Host 'physgun.prop' 'MPT.prop:GetAbsOrigin().z - MPT.from.z > 30' "tostring(MPT.prop:GetAbsOrigin())"
	Send-Guest '-attack' 2
	Send-Host 'lua_dostring MPT.look(MPT.guest(), 35, 45)'
	Send-Menu "'spawn','model',SBModelId('models/perftest/rocksground01c.mdl')"
	Send-Host "lua_dostring MPT.fx = MPT.newest(MPT.guest(), 'effect') MPT.fx:SetAbsOrigin(MPT.guest():Weapon_ShootPosition() + Vector(0, 120, 20)) MPT.from = MPT.fx:GetAbsOrigin() MPT.lookat(MPT.guest(), MPT.from)" 2
	Send-Guest '+attack' 1.5
	Send-Host 'lua_dostring MPT.look(MPT.guest(), -20, 140)' 2
	Test-Host 'physgun.effect' 'MPT.fx:GetAbsOrigin():DistTo(MPT.from) > 40' "tostring(MPT.fx:GetAbsOrigin())"
	Send-Guest '-attack' 1

	# the animation tool sends the guest the list of animations
	Send-Host 'lua_dostring MPT.look(MPT.guest(), 20, 0)'
	Send-Menu "'spawn','npc','citizen'" 3
	Test-Host 'spawn.npc' "MPT.count(MPT.guest(), 'npc') == 1"
	Send-Menu "'give','weapon_toolgun'" 3
	Send-Menu "'tool','animate'"
	Send-Host "lua_dostring MPT.lookat(MPT.guest(), MPT.newest(MPT.guest(), 'npc'):WorldSpaceCenter())" 1
	Send-Click 'attack2'
	Start-Sleep -Seconds 2
	Send-Guest "lua_dostring_cl MPT.check('anim.list', SBAnim.list ~= nil and #SBAnim.list > 10, SBAnim.list and #SBAnim.list)"
	Send-Guest 'lua_dostring_cl SBAnim.Close()'

	Send-Host "lua_dostring engine.CreateFakeClient('mpbot')" 3
	Send-Host 'lua_dostring MPT.bot()' 2
	Send-Host 'kick mpbot' 2

	# what a guest may not do. "cmd" sends the line to the server as it is
	Send-Host 'lua_dostring MPT.edicts = gEntList.NumberOfEdicts() MPT.all = #SB.Records' 1
	foreach ($line in 'lua_dostring MPT.pwned = 1', 'lua_dofile tests/mp_client.lua', 'ent_create prop_dynamic', 'sv_cheats 1',
		'changelevel dm_lockdown', 'map dm_lockdown', 'exec autoexec', 'kick 2', 'quit', 'sbox_maxprops 0',
		'hl2sb_menu removeeverything', 'hl2sb_menu cleanup') {
		Send-Guest "cmd $line" 1
	}
	Send-Guest 'lua_dostring MPT.pwned = 2' 2
	Test-Host 'refused.lua' 'MPT.pwned == nil'
	Test-Host 'refused.commands' "cvar.FindVar('sbox_maxprops'):GetInt() == 500 and MPT.guest() ~= nil and MPT.host():IsAlive()"
	Test-Host 'refused.cheats' "cvar.FindVar('sv_cheats'):GetInt() == 0 and gEntList.NumberOfEdicts() <= MPT.edicts" "gEntList.NumberOfEdicts()"
	Test-Host 'refused.cleanup' '#SB.Records == MPT.all' '#SB.Records'

	# sbnet both ways over the network, then what a changed client could send
	Send-Host 'lua_dofile tests/mp_net_server.lua'
	Send-Guest 'lua_dofile_cl tests/mp_net_client.lua'
	Send-Host 'lua_dostring MPN.send()' 5
	Send-Guest "lua_dostring_cl MPT.check('net.down', MPN.down == 1 and MPN.text == NetData(150000), MPN.down)"
	Send-Guest "lua_dostring_cl sbnet.SendToServer('t_up', NetData(100000))" 12
	Test-Host 'net.up' 'MPN.up == 1 and MPN.text == NetData(100000) and MPN.from == MPT.guest()' 'MPN.up'
	Send-Host 'sv_cheats 1' 3
	# sbnet_forge kind id total offset name textbytes; 15 = name length byte, "t_up", 10
	Send-Guest 'sbnet_forge 0 500 15 0 t_up 10' 1
	Test-Host 'net.forged' "MPN.up == 2 and MPN.text == string.rep('x', 10)" 'MPN.up'
	$from = (Get-Text $HostLog).Length
	foreach ($forged in '0 501 999999999 0 t_up 10', '1 502 15 0 t_up 10', '0 503 8 0 t_up 500', '0 504 15 10 t_up 5') {
		Send-Guest "sbnet_forge $forged" 1.2
	}
	Test-Host 'net.refused' 'MPN.up == 2' 'MPN.up'
	# in batches: all at once would overflow the client's own channel
	$flood = Join-Path $Mod 'cfg\sbnet_flood.cfg'
	foreach ($batch in 0..4) {
		(0..34 | ForEach-Object { "sbnet_forge 0 $(600 + 35 * $batch + $_) 15 0 t_up 10" }) | Set-Content $flood -Encoding ASCII
		Send-Guest 'exec sbnet_flood' 0.5
	}
	Start-Sleep -Seconds 2
	Test-Host 'net.flood' 'MPN.up > 30 and MPN.up < 170' 'MPN.up'
	(800..819 | ForEach-Object { "sbnet_forge 0 $_ 100000 0 t_up 10" }) | Set-Content $flood -Encoding ASCII
	Send-Guest 'exec sbnet_flood' 17
	Remove-Item $flood
	# the unfinished transfers have timed out and the player is heard again
	Send-Host 'lua_dostring MPN.up = 0'
	Send-Guest "lua_dostring_cl sbnet.SendToServer('t_up', 'still here')" 2
	Test-Host 'net.still' "MPN.up == 1 and MPN.text == 'still here'" 'MPN.up'
	$said = (Get-Text $HostLog).Substring($from)
	$reasons = 'a size or kind that is not allowed', 'a broken transfer', 'too many messages', 'too many unfinished transfers'
	$missing = @($reasons | Where-Object { $said -notmatch "sbnet: refused a message from player \d+: $_" })
	Add-Content $HostLog ("MPTR|net.log|" + $(if ($said -match 'sbnet: refused') { 'PASS' } else { 'FAIL' }) + "|not printed: $($missing -join ', ')")
	Send-Host 'sv_cheats 0'

	# OnRemove on the other computer
	Send-Host 'lua_dostring MPN.create()' 2
	Send-Guest 'lua_dostring_cl MPN.watch()'
	Send-Host 'lua_dostring UTIL.Remove(MPN.ent)' 2
	Send-Guest "lua_dostring_cl MPT.check('onremove.client', MPN.removed == 1, MPN.removed)"

	# the module: a sound from the server, refused when the player says so, and speech
	Send-Guest 'developer 1'
	$from = (Get-Text $ClientLog).Length
	Send-Host 'lua_dostring MPN.sound()' 5
	$heard = (Get-Text $ClientLog).Substring($from) -match 'sound: server sound \d+, [\d.]+ s late, playing'
	if (-not $HasModule) { Add-Content $ClientLog 'MPTR|extras.sound|SKIP|' }
	elseif ($GuestWithoutModule) { Add-Content $ClientLog ("MPTR|extras.sound|" + $(if (-not $heard) { 'PASS' } else { 'FAIL' }) + '|a guest without the module ignores it') }
	else { Add-Content $ClientLog ("MPTR|extras.sound|" + $(if ($heard) { 'PASS' } else { 'FAIL' }) + '|') }
	Send-Guest 'sb_audio_server 0'
	$from = (Get-Text $ClientLog).Length
	Send-Host 'lua_dostring MPN.sound()' 5
	$heard = (Get-Text $ClientLog).Substring($from) -match 'sound: server sound \d+'
	if (-not $HasModule) { Add-Content $ClientLog 'MPTR|extras.sound_off|SKIP|' }
	else { Add-Content $ClientLog ("MPTR|extras.sound_off|" + $(if (-not $heard) { 'PASS' } else { 'FAIL' }) + '|') }
	Send-Guest 'sb_audio_server 1'
	Send-Guest 'developer 0'
	Send-Host 'lua_dostring MPN.speak()' 8
	Send-Guest 'lua_dostring_cl MPN.level()' 1

	# leaving: the things stay, and the next one to join does not own them
	Send-Guest 'disconnect' 4
	Test-Host 'leave.things_stay' '#SB.Records == MPT.all and MPT.guest() == nil' '#SB.Records'
	Join-Host
	Send-Guest 'undo' 2
	Test-Host 'rejoin.undo_nothing' '#SB.Records == MPT.all and MPT.count(MPT.guest()) == 0' '#SB.Records'

	$from = (Get-Text $ClientLog).Length
	Send-Host 'changelevel dm_lockdown'
	$null = Wait-Text $ClientLog 'hello from client' $from 120
	Start-Sleep -Seconds 6
	Send-Host 'lua_dofile tests/mp_server.lua'
	Send-Guest 'lua_dofile_cl tests/mp_client.lua'
	Send-Guest "lua_dostring_cl MPT.joined('map.client')"
	Send-Host 'lua_dostring MPT.look(MPT.guest(), 50, MPT.guest():EyeAngles().y)'
	Send-Menu "'spawn','prop','melon'" 2
	Test-Host 'map.spawn' "MPT.count(MPT.guest(), 'prop') == 1"

	# the host closes the game
	$from = (Get-Text $ClientLog).Length
	Send-Host 'disconnect' 6
	$null = Wait-Text $ClientLog 'Server shutting down' $from 30
	Send-Guest "lua_dostring_cl print('unused')" 1
	$script:client.Refresh()
	$left = -not $script:client.HasExited -and $script:client.Responding
	Add-Content $ClientLog ("MPTR|close.client_menu|" + $(if ($left) { 'PASS' } else { 'FAIL' }) + '|')
}
catch {
	$problem = $_.Exception.Message
}
finally {
	foreach ($game in $script:client, $script:server) {
		if ($game -and -not $game.HasExited) { Stop-Process -Id $game.Id -Force; $null = $game.WaitForExit(15000) }
	}
	if (Test-Path $ConfigBackup) { Move-Item $ConfigBackup $Config -Force }
	$Module = Join-Path $Mod 'bin\sb_extras.dll'
	if (Test-Path "$Module.off") { Move-Item "$Module.off" $Module -Force }

	$report = New-Object System.Collections.Generic.List[string]
	$passed = 0; $failed = 0; $skipped = 0
	$text = (Get-Text $HostLog) + "`n" + (Get-Text $ClientLog)
	foreach ($name in $Expected) {
		$m = [regex]::Match($text, "MPTR\|$([regex]::Escape($name))\|(PASS|FAIL|SKIP)\|([^\r\n]*)")
		if ($m.Success -and ($m.Groups[1].Value -eq 'SKIP' -or $m.Groups[2].Value -eq 'SKIP')) { $skipped++; $report.Add("SKIP $name") }
		elseif ($m.Success -and $m.Groups[1].Value -eq 'PASS') { $passed++; $report.Add("PASS $name $($m.Groups[2].Value)") }
		else { $failed++; $line = "FAIL $name " + $(if ($m.Success) { $m.Groups[2].Value } else { 'no result' }); $report.Add($line); Write-Host $line }
	}
	$errors = @([regex]::Matches($text, "(?m)^.*(ConCommand '.*' Failed|sandbox: |stack traceback|Host_Error|lua:\d+:).*$") | ForEach-Object { $_.Value.Trim() })
	if ($errors.Count) { $failed++; $report.Add("FAIL log.no_errors $($errors -join ' // ')"); Write-Host $report[$report.Count - 1] }
	else { $passed++; $report.Add('PASS log.no_errors') }
	if ($problem) { $failed++; $report.Add("FAIL runner $problem"); Write-Host "FAIL runner $problem" }

	$summary = "SUMMARY: $passed passed, $failed failed, $skipped skipped - " + $(if ($failed) { 'FAILED' } else { 'OK' })
	@("HL2: Sandbox two player test, $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')") + $report + $summary | Set-Content -Path $Results -Encoding UTF8
	Write-Host $summary
	Write-Host "Results: $Results"
}
exit $(if ($failed) { 1 } else { 0 })
