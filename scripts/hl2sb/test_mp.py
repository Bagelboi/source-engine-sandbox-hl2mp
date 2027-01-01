#!/usr/bin/env python3
"""Two players on Linux: hosts a sandbox game, joins it with a second copy of the game
over 127.0.0.1 and checks what the second player can and cannot do. What test_mp.ps1
does on Windows, in the same order. Writes hl2sb/mp_test_results.log; exit code 0 only
if every check passed.

    python3 scripts/hl2sb/test_mp.py <game folder> [--guest-without-module]

--guest-without-module: with sb_extras installed, the second game starts without it.
Close the game first. Only the two processes started here are ever stopped.
"""
import os
import re
import shutil
import sys
import time

from game_driver import Game, TestError, hello_script, read_text, running_games

HERE = os.path.dirname(os.path.abspath(__file__))

# every check below has to report
EXPECTED = """join.client join.server join.replicated spawn.prop spawn.npc see.guests_prop see.hosts_prop
tool.weld tool.undo physgun.prop physgun.effect anim.list bot.limit_per_player bot.undo_own_only
refused.lua refused.commands refused.cheats refused.cleanup leave.things_stay rejoin.undo_nothing
map.client map.spawn close.client_menu
net.down net.up net.forged net.refused net.flood net.still net.log onremove.client
extras.sound extras.sound_off extras.speech extras.level""".split()


class Run:
    def __init__(self, folder, without_module):
        self.folder, self.without_module = folder, without_module
        self.mod = os.path.join(folder, "hl2sb")
        self.host_log = os.path.join(self.mod, "mp_host.log")
        self.guest_log = os.path.join(self.mod, "mp_client.log")
        self.results = os.path.join(self.mod, "mp_test_results.log")
        self.module = os.path.join(self.mod, "bin", "sb_extras.so")
        self.server = self.client = None
        self.noted = []     # results found here and not by a script

    # -- helpers ------------------------------------------------------------------

    def wait_text(self, path, pattern, start, seconds):
        end = time.monotonic() + seconds
        while True:
            match = re.search(pattern, read_text(path)[start:])
            if match:
                return match
            if time.monotonic() > end:
                raise TestError("not seen in %s in %s s: %s" % (path, seconds, pattern))
            time.sleep(0.25)

    def host(self, command, wait=0.5):
        self.server.send(command, wait)

    def guest(self, command, wait=0.5):
        self.client.send(command, wait)

    def check(self, name, condition, detail="''"):
        self.host("lua_dostring MPT.check('%s', %s, %s)" % (name, condition, detail))

    def note(self, name, ok, detail=""):
        self.noted.append("MPTR|%s|%s|%s" % (name, ok if isinstance(ok, str) else "PASS" if ok else "FAIL", detail))

    def menu(self, words, wait=1.5):
        """The request the build menu makes."""
        self.guest("lua_dostring_cl engine.RequestSandbox(%s)" % words, wait)

    def click(self, button):
        self.guest("+" + button, 0.8)
        self.guest("-" + button, 1)

    def start(self, name, arguments):
        output = os.path.join(self.mod, name + "_game.log")
        game = Game(self.folder, ["-w", "640", "-h", "480", "-console", "-multirun"] + arguments, output)
        try:
            # the main menu is there
            self.wait_text(output, "server.so loaded for", 0, 60)
        except TestError:
            game.close()
            raise
        time.sleep(10)
        # else there are no sounds: only one window can be the active one
        game.send("snd_mute_losefocus 0")
        return game

    def join(self):
        start = len(read_text(self.guest_log))
        self.guest("connect 127.0.0.1:27015")
        self.wait_text(self.guest_log, "hello from client", start, 90)
        time.sleep(5)
        self.guest("lua_dofile_cl tests/mp_client.lua")

    def position(self, name, of):
        start = len(read_text(self.host_log))
        self.host("lua_dostring MPT.pos('%s', %s)" % (name, of))
        match = self.wait_text(self.host_log, r"MPTPOS\|%s\|(-?\d+)\|(-?\d+)\|(-?\d+)" % name, start, 15)
        return ", ".join(match.groups())

    # -- the test -----------------------------------------------------------------

    def play(self):
        host, guest, check = self.host, self.guest, self.check
        self.server = self.start("mp_host", ["+con_logfile", "mp_host.log"])
        host("gamemode sandbox")
        # no "maxplayers": the sandbox's default has to leave room for friends
        host("map sb_field")
        self.wait_text(self.host_log, "connected", 0, 120)
        time.sleep(5)
        host("lua_dofile tests/mp_server.lua")
        # else 127.0.0.1 means "this process" to the engine
        host("net_usesocketsforloopback 1")

        has_module = os.path.exists(self.module)
        # the host has loaded it by now; a loaded library can be renamed
        if self.without_module and has_module:
            os.rename(self.module, self.module + ".off")
        self.client = self.start("mp_client", ["-port", "27016", "-clientport", "27006", "+con_logfile", "mp_client.log"])
        guest("net_usesocketsforloopback 1")
        # a value the client can only have from the server
        host("sb_gmod9_toolgun 0")
        self.join()
        guest("lua_dostring_cl MPT.joined('join.client')")
        guest("lua_dostring_cl MPT.check('join.replicated', cvar.FindVar('sb_gmod9_toolgun'):GetString() == '0')")
        host("sb_gmod9_toolgun 1")
        check("join.server", "MPT.guest() ~= nil and MPT.guest():IsAlive() and SB.Owner(MPT.guest()) ~= SB.Owner(MPT.host())")

        # spawning, and each sees what the other made
        host("lua_dostring MPT.place()", 1)
        host("lua_dostring MPT.look(MPT.guest(), 35, -90)")
        self.menu("'spawn','prop','crate'")
        host("lua_dostring MPT.look(MPT.guest(), 35, -45)")
        self.menu("'spawn','prop','crate'")
        check("spawn.prop", "MPT.count(MPT.guest(), 'prop') == 2", "MPT.count(MPT.guest())")
        host("lua_dostring MPT.look(MPT.host(), 35, 90)")
        host("hl2sb_menu spawn prop melon", 7)     # it rolls for a while
        at = self.position("mine", "MPT.newest(MPT.guest(), 'prop')")
        guest("lua_dostring_cl MPT.see('see.guests_prop', %s)" % at)
        at = self.position("his", "MPT.newest(MPT.host(), 'prop')")
        guest("lua_dostring_cl MPT.see('see.hosts_prop', %s)" % at)

        # the tool gun, clicked by the guest: weld the two crates, then undo
        self.menu("'give','weapon_toolgun'", 3)
        self.menu("'tool','weld'")
        for crate in (1, 2):
            host("lua_dostring MPT.lookat(MPT.guest(), MPT.things(MPT.guest(), 'prop')[%d].ent:WorldSpaceCenter())" % crate, 1)
            self.click("attack")
        check("tool.weld", "MPT.count(MPT.guest(), 'weld') == 1")
        guest("undo", 2)
        check("tool.undo", "MPT.count(MPT.guest(), 'weld') == 0 and MPT.count(MPT.guest(), 'prop') == 2")

        # the physgun, on a prop and on a model without physics that is an effect
        self.menu("'give','weapon_physgun'", 3)
        host("lua_dostring MPT.prop = MPT.newest(MPT.guest(), 'prop') MPT.from = MPT.prop:GetAbsOrigin() "
             "MPT.lookat(MPT.guest(), MPT.prop:WorldSpaceCenter())", 1)
        guest("+attack", 1.5)
        host("lua_dostring MPT.look(MPT.guest(), -15, -20)", 2)
        check("physgun.prop", "MPT.prop:GetAbsOrigin().z - MPT.from.z > 30", "tostring(MPT.prop:GetAbsOrigin())")
        guest("-attack", 2)
        host("lua_dostring MPT.look(MPT.guest(), 35, 45)")
        self.menu("'spawn','model',SBModelId('models/perftest/rocksground01c.mdl')")
        host("lua_dostring MPT.fx = MPT.newest(MPT.guest(), 'effect') "
             "MPT.fx:SetAbsOrigin(MPT.guest():Weapon_ShootPosition() + Vector(0, 120, 20)) "
             "MPT.from = MPT.fx:GetAbsOrigin() MPT.lookat(MPT.guest(), MPT.from)", 2)
        guest("+attack", 1.5)
        host("lua_dostring MPT.look(MPT.guest(), -20, 140)", 2)
        check("physgun.effect", "MPT.fx:GetAbsOrigin():DistTo(MPT.from) > 40", "tostring(MPT.fx:GetAbsOrigin())")
        guest("-attack", 1)

        # the animation tool sends the guest the list of animations
        host("lua_dostring MPT.look(MPT.guest(), 20, 0)")
        self.menu("'spawn','npc','citizen'", 3)
        check("spawn.npc", "MPT.count(MPT.guest(), 'npc') == 1")
        self.menu("'give','weapon_toolgun'", 3)
        self.menu("'tool','animate'")
        host("lua_dostring MPT.lookat(MPT.guest(), MPT.newest(MPT.guest(), 'npc'):WorldSpaceCenter())", 1)
        self.click("attack2")
        time.sleep(2)
        guest("lua_dostring_cl MPT.check('anim.list', SBAnim.list ~= nil and #SBAnim.list > 10, SBAnim.list and #SBAnim.list)")
        guest("lua_dostring_cl SBAnim.Close()")

        host("lua_dostring engine.CreateFakeClient('mpbot')", 3)
        host("lua_dostring MPT.bot()", 2)
        host("kick mpbot", 2)

        # what a guest may not do. "cmd" sends the line to the server as it is
        host("lua_dostring MPT.edicts = gEntList.NumberOfEdicts() MPT.all = #SB.Records", 1)
        for line in ("lua_dostring MPT.pwned = 1", "lua_dofile tests/mp_client.lua", "ent_create prop_dynamic",
                     "sv_cheats 1", "changelevel dm_lockdown", "map dm_lockdown", "exec autoexec", "kick 2", "quit",
                     "sbox_maxprops 0", "hl2sb_menu removeeverything", "hl2sb_menu cleanup"):
            guest("cmd " + line, 1)
        guest("lua_dostring MPT.pwned = 2", 2)
        check("refused.lua", "MPT.pwned == nil")
        check("refused.commands", "cvar.FindVar('sbox_maxprops'):GetInt() == 500 and MPT.guest() ~= nil and MPT.host():IsAlive()")
        check("refused.cheats", "cvar.FindVar('sv_cheats'):GetInt() == 0 and gEntList.NumberOfEdicts() <= MPT.edicts",
              "gEntList.NumberOfEdicts()")
        check("refused.cleanup", "#SB.Records == MPT.all", "#SB.Records")

        self.network()
        self.sounds(has_module)

        # leaving: the things stay, and the next one to join does not own them
        guest("disconnect", 4)
        check("leave.things_stay", "#SB.Records == MPT.all and MPT.guest() == nil", "#SB.Records")
        self.join()
        guest("undo", 2)
        check("rejoin.undo_nothing", "#SB.Records == MPT.all and MPT.count(MPT.guest()) == 0", "#SB.Records")

        start = len(read_text(self.guest_log))
        host("changelevel dm_lockdown")
        self.wait_text(self.guest_log, "hello from client", start, 120)
        time.sleep(6)
        host("lua_dofile tests/mp_server.lua")
        guest("lua_dofile_cl tests/mp_client.lua")
        guest("lua_dostring_cl MPT.joined('map.client')")
        host("lua_dostring MPT.look(MPT.guest(), 50, MPT.guest():EyeAngles().y)")
        self.menu("'spawn','prop','melon'", 2)
        check("map.spawn", "MPT.count(MPT.guest(), 'prop') == 1")

        # the host closes the game; the guest is back in a menu that answers
        start = len(read_text(self.guest_log))
        host("disconnect", 6)
        self.wait_text(self.guest_log, "Server shutting down", start, 30)
        guest("echo still_here", 1)
        self.note("close.client_menu", "still_here" in read_text(self.guest_log)[start:])

    def network(self):
        """sbnet both ways over the network, then what a changed client could send."""
        host, guest, check = self.host, self.guest, self.check
        host("lua_dofile tests/mp_net_server.lua")
        guest("lua_dofile_cl tests/mp_net_client.lua")
        host("lua_dostring MPN.send()", 5)
        guest("lua_dostring_cl MPT.check('net.down', MPN.down == 1 and MPN.text == NetData(150000), MPN.down)")
        guest("lua_dostring_cl sbnet.SendToServer('t_up', NetData(100000))", 12)
        check("net.up", "MPN.up == 1 and MPN.text == NetData(100000) and MPN.from == MPT.guest()", "MPN.up")
        host("sv_cheats 1", 3)
        # sbnet_forge kind id total offset name textbytes; 15 = name length byte, "t_up", 10
        guest("sbnet_forge 0 500 15 0 t_up 10", 1)
        check("net.forged", "MPN.up == 2 and MPN.text == string.rep('x', 10)", "MPN.up")
        start = len(read_text(self.host_log))
        for forged in ("0 501 999999999 0 t_up 10", "1 502 15 0 t_up 10", "0 503 8 0 t_up 500", "0 504 15 10 t_up 5"):
            guest("sbnet_forge " + forged, 1.2)
        check("net.refused", "MPN.up == 2", "MPN.up")
        # in batches: all at once would overflow the client's own channel
        flood = os.path.join(self.mod, "cfg", "sbnet_flood.cfg")
        try:
            for batch in range(5):
                with open(flood, "w") as file:
                    file.writelines("sbnet_forge 0 %d 15 0 t_up 10\n" % (600 + 35 * batch + i) for i in range(35))
                guest("exec sbnet_flood", 0.5)
            time.sleep(2)
            check("net.flood", "MPN.up > 30 and MPN.up < 170", "MPN.up")
            with open(flood, "w") as file:
                file.writelines("sbnet_forge 0 %d 100000 0 t_up 10\n" % i for i in range(800, 820))
            guest("exec sbnet_flood", 17)
        finally:
            os.remove(flood)
        # the unfinished transfers have timed out and the player is heard again
        host("lua_dostring MPN.up = 0")
        guest("lua_dostring_cl sbnet.SendToServer('t_up', 'still here')", 2)
        check("net.still", "MPN.up == 1 and MPN.text == 'still here'", "MPN.up")
        said = read_text(self.host_log)[start:]
        missing = [reason for reason in ("a size or kind that is not allowed", "a broken transfer", "too many messages",
                                         "too many unfinished transfers")
                   if not re.search(r"sbnet: refused a message from player \d+: " + reason, said)]
        self.note("net.log", "sbnet: refused" in said, "not printed: " + ", ".join(missing))
        host("sv_cheats 0")

        # OnRemove on the other computer
        host("lua_dostring MPN.create()", 2)
        guest("lua_dostring_cl MPN.watch()")
        host("lua_dostring UTIL.Remove(MPN.ent)", 2)
        guest("lua_dostring_cl MPT.check('onremove.client', MPN.removed == 1, MPN.removed)")

    def sounds(self, has_module):
        """The module: a sound from the server, refused when the player says so, and speech."""
        self.guest("developer 1")
        start = len(read_text(self.guest_log))
        self.host("lua_dostring MPN.sound()", 5)
        heard = bool(re.search(r"sound: server sound \d+, [\d.]+ s late, playing", read_text(self.guest_log)[start:]))
        if not has_module:
            self.note("extras.sound", "SKIP")
        elif self.without_module:
            self.note("extras.sound", not heard, "a guest without the module ignores it")
        else:
            self.note("extras.sound", heard)
        self.guest("sb_audio_server 0")
        start = len(read_text(self.guest_log))
        self.host("lua_dostring MPN.sound()", 5)
        heard = bool(re.search(r"sound: server sound \d+", read_text(self.guest_log)[start:]))
        self.note("extras.sound_off", not heard if has_module else "SKIP")
        self.guest("sb_audio_server 1")
        self.guest("developer 0")
        self.host("lua_dostring MPN.speak()", 8)
        self.guest("lua_dostring_cl MPN.level()", 1)

    # -- the result ---------------------------------------------------------------

    def evaluate(self, problem):
        report, passed, failed, skipped = [], 0, 0, 0
        text = "\n".join([read_text(self.host_log), read_text(self.guest_log)] + self.noted)
        for name in EXPECTED:
            match = re.search(r"MPTR\|%s\|(PASS|FAIL|SKIP)\|([^\r\n]*)" % re.escape(name), text)
            if match and "SKIP" in match.groups():
                skipped += 1
                report.append("SKIP " + name)
            elif match and match.group(1) == "PASS":
                passed += 1
                report.append("PASS %s %s" % (name, match.group(2)))
            else:
                failed += 1
                report.append("FAIL %s %s" % (name, match.group(2) if match else "no result"))
        errors = re.findall(r"(?m)^.*(?:ConCommand '.*' Failed|sandbox: |stack traceback|Host_Error|lua:\d+:).*$", text)
        passed, failed = (passed, failed + 1) if errors else (passed + 1, failed)
        report.append("FAIL log.no_errors " + " // ".join(errors) if errors else "PASS log.no_errors")
        if problem:
            failed += 1
            report.append("FAIL runner %s" % problem)
        summary = "SUMMARY: %d passed, %d failed, %d skipped - %s" % (passed, failed, skipped, "FAILED" if failed else "OK")
        header = "HL2: Sandbox two player test, " + time.strftime("%Y-%m-%d %H:%M:%S")
        with open(self.results, "w", encoding="utf-8") as file:
            file.write("\n".join([header] + report + [summary]) + "\n")
        print("\n".join([line for line in report if line.startswith("FAIL")] + [summary, "Results: " + self.results]))
        return 1 if failed else 0

    def run(self):
        config = os.path.join(self.mod, "cfg", "config.cfg")
        backup = config + ".mptest"
        if os.path.exists(config):
            shutil.copy2(config, backup)
        tests = os.path.join(self.mod, "lua", "tests")
        os.makedirs(tests, exist_ok=True)
        for name in os.listdir(os.path.join(HERE, "tests")):
            if name.startswith("mp_"):
                shutil.copy2(os.path.join(HERE, "tests", name), os.path.join(tests, name))
        for path in (self.host_log, self.guest_log, self.results):
            if os.path.exists(path):
                os.remove(path)
        hello, problem = hello_script(self.mod), None
        try:
            self.play()
        except TestError as error:
            problem = error
        finally:
            for game in (self.client, self.server):
                if game:
                    game.close()
            os.remove(hello)
            if os.path.exists(backup):
                os.replace(backup, config)
            if os.path.exists(self.module + ".off"):
                os.rename(self.module + ".off", self.module)
        return self.evaluate(problem)


def main():
    arguments = [a for a in sys.argv[1:] if a != "--guest-without-module"]
    if len(arguments) != 1 or not os.path.isfile(os.path.join(arguments[0], "hl2_launcher")):
        sys.exit("usage: test_mp.py <game folder, with hl2_launcher in it> [--guest-without-module]")
    if running_games():
        sys.exit("hl2_launcher is already running. Close the game first.")
    return Run(os.path.abspath(arguments[0]), len(arguments) != len(sys.argv) - 1).run()


if __name__ == "__main__":
    sys.exit(main())
