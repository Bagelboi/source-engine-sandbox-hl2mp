#!/usr/bin/env python3
"""Runs the HL2: Sandbox Lua tests in the real game on Linux, on two maps, and writes
hl2sb/lua_test_results.log: what test_lua.ps1 does on Windows, in the same order.
Exit code 0 only if every test passed.

    python3 scripts/hl2sb/test_lua.py <game folder>

Close the game first. Only the process started here is ever stopped.
"""
import os
import re
import shutil
import sys
import time

from game_driver import Game, TestError, hello_script, read_text, running_games

HERE = os.path.dirname(os.path.abspath(__file__))
MAPS = {"map1": "dm_lockdown", "map2": "sb_field"}


class Run:
    def __init__(self, folder):
        self.folder = folder
        self.mod = os.path.join(folder, "hl2sb")
        self.log = os.path.join(self.mod, "lua_debug.log")
        self.results = os.path.join(self.mod, "lua_test_results.log")
        self.tests = os.path.join(self.mod, "lua", "tests")
        self.report, self.passed, self.failed, self.skipped = [], 0, 0, 0
        self.game = None
        self.phase = ""

    # -- helpers ------------------------------------------------------------------

    def result(self, ok, name, expected, actual):
        self.passed += bool(ok)
        self.failed += not ok
        line = "%s %s | expected: %s | actual: %s" % ("PASS" if ok else "FAIL", name, expected, actual)
        self.report.append(line)
        if not ok:
            print(line)

    def lines(self):
        return [line for line in read_text(self.log).splitlines() if line]

    def expect(self, name, pattern, start, seconds):
        end = time.monotonic() + seconds
        while True:
            if any(re.search(pattern, line) for line in self.lines()[start:]):
                seen = "found"
                break
            if self.game.exited() or time.monotonic() > end:
                seen = "the game exited" if self.game.exited() else "not seen in %s s" % seconds
                break
            time.sleep(0.25)
        self.result(seen == "found", name, "log line /%s/" % pattern, seen)
        return seen == "found"

    def send(self, command, wait=0.0):
        self.game.send(command, wait)

    def suite(self, side, name, wait=0.0, finished=None):
        """Runs tests/<name>.lua and waits for its end."""
        start = len(self.lines())
        self.send("%s tests/%s.lua" % ("lua_dofile_cl" if side == "client" else "lua_dofile", name))
        self.expect("%s.%s_finished" % (self.phase, name), r"@@DONE\|%s\|%s\|%s$" % (self.phase, side, finished or name),
                    start, 30)
        time.sleep(wait)

    def hold(self, command, seconds, after=0.0):
        self.send("+" + command)
        time.sleep(seconds)
        self.send("-" + command)
        time.sleep(after)

    # -- files of a run -----------------------------------------------------------

    def files(self):
        lua = os.path.join(self.mod, "lua")
        addon = os.path.join(self.mod, "addons", "lua_test_addon")
        copies = [("module.lua", os.path.join(lua, "includes", "modules", "lua_test_module.lua")),
                  ("outside.lua", os.path.join(self.mod, "lua_test_outside.lua")),
                  ("broken_entity.lua", os.path.join(lua, "entities", "lua_test_broken", "init.lua")),
                  ("broken_weapon.lua", os.path.join(lua, "weapons", "lua_test_badweapon", "init.lua")),
                  ("broken_weapon.lua", os.path.join(lua, "weapons", "lua_test_badweapon", "cl_init.lua"))]
        entity = os.path.join(addon, "lua", "entities", "sent_lua_test_addon")
        copies += [("addon_entity.lua", os.path.join(entity, "init.lua")),
                   ("addon_entity.lua", os.path.join(entity, "cl_init.lua")),
                   ("addon_entity.lua", os.path.join(addon, "outside.lua"))]
        made = [os.path.join(lua, "includes", "modules", "lua_test_bytecode.lua"),
                os.path.join(self.tests, "_bytecode.lua"), os.path.join(self.tests, "_scratch.txt"),
                os.path.join(lua, "game", "shared", "lua_test_hello.lua")]
        folders = [os.path.join(lua, "entities", "lua_test_broken"),
                   os.path.join(lua, "weapons", "lua_test_badweapon"), addon]
        return copies, made, folders

    def prepare(self):
        os.makedirs(self.tests, exist_ok=True)
        for name in os.listdir(os.path.join(HERE, "tests")):
            shutil.copy2(os.path.join(HERE, "tests", name), os.path.join(self.tests, name))
        # the tests spawn the examples; they stay, as a modder would want them
        shutil.copytree(os.path.join(HERE, "examples"), self.mod, dirs_exist_ok=True)
        copies, made, _ = self.files()
        for name, target in copies:
            os.makedirs(os.path.dirname(target), exist_ok=True)
            shutil.copyfile(os.path.join(HERE, "tests", name), target)
        for path in [self.log, self.log + ".old", self.results] + made:
            if os.path.exists(path):
                os.remove(path)
        hello_script(self.mod)

    def clean(self):
        copies, made, folders = self.files()
        for path in [target for _, target in copies] + made:
            if os.path.exists(path):
                os.remove(path)
        for folder in folders:
            shutil.rmtree(folder, ignore_errors=True)

    # -- the tests ----------------------------------------------------------------

    def play(self):
        arguments = ["-w", "640", "-h", "480", "-condebug"]
        self.game = Game(self.folder, arguments, os.path.join(self.mod, "lua_test_game.log"))
        if not self.expect("startup.client_ready", r"\[client\] client ready", 0, 90):
            raise TestError("the game did not start")
        time.sleep(4)
        self.send("lua_debug_log 1")
        # else there are no sounds whenever the window is not the active one
        self.send("snd_mute_losefocus 0")
        self.send("gamemode sandbox")

        for self.phase, name in MAPS.items():
            if self.phase != "map1":
                start = len(self.lines())
                self.send("disconnect")
                self.expect(self.phase + ".server_shutdown", r"\[server\] state shutdown", start, 30)
                self.expect(self.phase + ".client_shutdown", r"\[client\] state shutdown", start, 30)
            self.load(name)
            self.basics()
            if self.phase == "map1":
                self.only_first_map()
            else:
                self.only_open_map()
            self.scripted()
            if self.phase == "map1":
                self.network_and_module()
        self.deathmatch()
        self.quit()

    def load(self, name):
        phase, start = self.phase, len(self.lines())
        self.send("map " + name)
        if not (self.expect(phase + ".server_in_game", r"\[server\] client active:", start, 120)
                and self.expect(phase + ".client_in_game", r"\[client\] level loaded", start, 60)):
            raise TestError(name + " did not load")
        time.sleep(2)
        if phase != "dm":
            self.expect(phase + ".server_map_name", r"\[server\] map " + name, start, 1)
            self.expect(phase + ".client_map_name", r"\[client\] map .*" + name, start, 1)
            self.expect(phase + ".server_shared_script", r"\[server\] print: hello from server", start, 1)
            self.expect(phase + ".client_shared_script", r"\[client\] print: hello from client", start, 1)
        self.send('lua_dostring TEST_PHASE="%s"' % phase)
        self.send('lua_dostring_cl TEST_PHASE="%s"' % phase)

    def basics(self):
        phase = self.phase
        # an error must be recorded, with a traceback, and must not stop later scripts
        start = len(self.lines())
        self.send('lua_dostring error("boom_server_%s")' % phase)
        self.send('lua_dostring_cl error("boom_client_%s")' % phase)
        self.expect(phase + ".server_error_logged", r"\[server\] error: .*boom_server_" + phase, start, 10)
        self.expect(phase + ".client_error_logged", r"\[client\] error: .*boom_client_" + phase, start, 10)
        self.expect(phase + ".error_traceback", r"\[(server|client)\] \t.*: in ", start, 2)

        self.suite("server", "server", finished="base")
        self.suite("client", "client", finished="base")
        self.suite("server", "values")
        self.suite("server", "values_server", finished="engine")
        self.suite("client", "values")
        self.suite("client", "values_client", finished="engine")
        start = len(self.lines())
        self.send("luatest_server_cmd one two")
        self.send("luatest_client_cmd three four")
        ran = r"\[%s\] print: concommand ran luatest_%s_cmd %s by player"
        self.expect(phase + ".server_concommand", ran % ("server", "server", "one two"), start, 10)
        self.expect(phase + ".client_concommand", ran % ("client", "client", "three four"), start, 10)

        self.suite("server", "entities", 1)     # the removed prop is deleted at the end of a frame
        self.suite("server", "entities_after")
        self.suite("client", "entities_client")

        start = len(self.lines())
        self.send("lua_dofile_cl tests/_bytecode.lua")
        self.expect(phase + ".cpp_dofile_refuses_bytecode",
                    r"\[client\] error: .*binary chunks are not allowed", start, 10)
        self.send("lua_dofile_cl ../lua_test_outside.lua")
        self.suite("client", "client_after", finished="after")
        self.suite("server", "gamemode")
        self.send("lua_dofile_cl tests/gamemode_client.lua", 1)
        self.suite("client", "gamemode_client_after")

    def only_first_map(self):
        self.suite("server", "physgun_npc")
        # VGUI bindings and the build menu
        self.suite("client", "vgui_client", 1)
        self.send("+buildmenu", 1)
        self.suite("client", "vgui_client_after")
        self.send("-buildmenu")
        # the Derma library and the example editor
        self.suite("client", "derma_client")
        self.send("texteditor", 1)
        self.suite("client", "derma_client_after")
        # HTTP refusals and JSON: needs no network
        self.send("lua_dofile tests/http_common.lua")
        self.suite("client", "http_common", 8)
        self.send("lua_dofile tests/http_common_after.lua")
        self.suite("client", "http_common_after")
        # texts in the world and downloaded sounds
        self.suite("server", "world")
        self.suite("client", "world_client")

    def only_open_map(self):
        # the sandbox spawn menu and tools
        self.suite("server", "sandbox", 1)
        self.suite("client", "sandbox_client", 1)
        self.suite("client", "sandbox_client_after")
        self.suite("server", "sandbox_after")
        # faces: posed by the server, seen by the client, still held a moment later
        self.suite("server", "face", 1)
        self.suite("client", "face_client")
        self.suite("server", "face_after")
        # the tool gun: things are set up, left to move, then looked at. It has to have
        # been drawn, and a held press must still be one action
        self.suite("server", "tools", 3)
        self.hold("attack", 1.2, 3)
        self.suite("server", "tools_after")
        self.suite("client", "tools_client")
        # powered things, with the key command held for a moment
        self.suite("server", "powered")
        self.send("+sb_thrust", 1.2)
        self.suite("server", "powered_after")
        self.send("-sb_thrust")
        self.suite("server", "save")

        # footsteps, the animation tool, the physgun on an NPC, remove everything
        self.suite("server", "features")
        self.suite("server", "features_aim", 2)
        self.send("+attack", 1)
        self.suite("server", "features_held", 2)
        self.suite("server", "features_lifted")
        self.send("-attack", 4)
        self.suite("server", "features_after", 1)
        self.suite("server", "features_removed", 2)
        self.suite("client", "features_client", 2)
        self.suite("client", "features_client_after")
        self.suite("server", "features_again", 2)
        self.send("+attack", 1)
        self.suite("server", "features_gone")
        self.send("-attack")
        self.suite("server", "features_death_aim", 2)
        self.send("+attack", 1)
        self.suite("server", "features_death_held")
        self.send("kill", 1)
        self.send("-attack")
        self.suite("server", "features_death", 3)

        # the Props tab and its models; the box needs a moment to fall
        self.suite("server", "proplists", 3)
        self.suite("server", "proplists_after")
        self.suite("client", "proplists_client")

        # the physgun on an effect
        self.suite("server", "physeffect", 2)
        self.send("+attack", 1)
        self.suite("server", "physeffect_held", 1)
        self.suite("client", "physeffect_client")
        self.send("-attack", 1)
        self.suite("server", "physeffect_after", 1)
        self.suite("client", "physeffect_away")

        # the physgun on a ragdoll's head
        self.suite("server", "fixes_ragdoll", 4)
        self.suite("server", "fixes_ragdoll_aim")
        self.send("+attack", 2)
        self.suite("server", "fixes_ragdoll_held")
        self.suite("client", "fixes_ragdoll_client")
        self.send("-attack", 1)

        # player models: two changes at once, then one that does not exist
        self.send("cl_playermodel models/humans/group03/male_02.mdl")
        self.send("cl_playermodel models/humans/group03/female_01.mdl", 2)
        self.suite("server", "fixes_model")
        self.send("cl_playermodel models/player/no_such.mdl", 2)
        self.suite("server", "fixes_model_refused")
        self.send("cl_playermodel models/player/combine_soldier.mdl")

        # friendly fire, NPC weapons, the AI switch
        self.suite("server", "fixes_npc", 6)
        self.suite("server", "fixes_npc_after")

    def scripted(self):
        # scripted entities and weapons; the objects stay for the map change
        self.send("sv_cheats 1")
        self.send("ent_create prop_example", 1)
        self.suite("server", "scripted", 2)
        self.hold("attack", 0.4, 1)
        start = len(self.lines())
        self.suite("server", "scripted_fired")
        self.suite("client", "scripted_client")
        new = "\n".join(self.lines()[start:])
        server = re.findall(r"\[server\] print: CLIP (\d+)", new)
        client = re.findall(r"\[client\] print: CLIENTCLIP (\d+)", new)
        self.result(server and server == client, self.phase + ".clip_agrees", "server and client clip equal",
                    "server %s client %s" % (server, client))
        # the .357 takes 3.5 s of game time, which lags in a window without focus
        self.hold("reload", 0.3, 5)
        self.suite("server", "scripted_reload", 4)
        self.send("lua_dofile tests/scripted_pickup.lua", 2)
        self.suite("server", "scripted_after")

    def network_and_module(self):
        # sbnet, ENT:OnRemove and the sb_extras module
        for side, name, wait in (
                ("client", "net_client", 0.5), ("server", "net", 6),    # 200 KB to the client, then 100 KB back
                ("client", "net_client_after", 8), ("server", "net_after", 0.5),
                ("server", "onremove", 2), ("client", "onremove_client", 0.5), ("server", "onremove_remove", 1),
                ("server", "onremove_after", 0.5), ("client", "onremove_client_after", 0.5),
                ("server", "extras", 0.5), ("client", "extras_client", 1),
                # past the ten seconds of the sound limit the tests before used up
                ("client", "extras_client_after", 11),
                ("server", "extras_speak", 12), ("server", "extras_after", 0.5)):
            self.suite(side, name, wait)

    def deathmatch(self):
        # the other gamemode, from the next map on
        self.phase = "dm"
        start = len(self.lines())
        self.send("disconnect")
        self.expect("dm.server_shutdown", r"\[server\] state shutdown", start, 30)
        self.send("gamemode deathmatch")
        self.load(MAPS["map1"])
        self.suite("server", "gamemode_dm")
        self.suite("client", "gamemode_dm")
        self.send("gamemode sandbox")

    def quit(self):
        start = len(self.lines())
        self.send("quit")
        self.expect("quit.server_shutdown", r"\[server\] state shutdown", start, 30)
        self.expect("quit.client_shutdown", r"\[client\] state shutdown", start, 30)
        end = time.monotonic() + 30
        while not self.game.exited() and time.monotonic() < end:
            time.sleep(0.25)
        code = self.game.process.poll()
        self.result(code == 0, "quit.exit_code", "0", "the game did not exit" if code is None else code)

    # -- what the log says --------------------------------------------------------

    def evaluate(self):
        lines = self.lines()
        # every test in the manifest has to have reported, on every map it belongs to
        seen = {}
        for line in lines:
            match = re.search(r"\[(server|client)\] print: @@T\|([^|]*)\|([^|]*)\|([^|]*)\|(PASS|FAIL|SKIP)\|([^|]*)\|(.*)$", line)
            if match:
                by, phase, side, name, verdict, expected, actual = match.groups()
                ok = verdict != "FAIL" and by == side
                if (phase, side, name) not in seen or not ok:
                    seen[phase, side, name] = (ok, expected, actual, ok and verdict == "SKIP")
        wanted = set()
        for entry in read_text(os.path.join(HERE, "tests", "manifest.txt")).splitlines():
            if not entry.strip() or entry.startswith("#"):
                continue
            side, _, name, *only = entry.split()
            for phase in only or MAPS:
                key = (phase, side, name)
                wanted.add(key)
                if key not in seen:
                    self.result(False, ".".join(key), "a result line", "none")
                elif seen[key][3]:
                    self.skipped += 1
                    self.report.append("SKIP " + ".".join(key))
                else:
                    self.result(seen[key][0], ".".join(key), seen[key][1], seen[key][2])
        for key in seen.keys() - wanted:
            self.result(False, ".".join(key), "listed in manifest.txt", "not listed")

        # errors other than the ones the tests provoke on purpose
        provoked = (r"boom_(server|client)_map|binary chunks are not allowed|access denied|boom_script"
                    r"|boom in (client )?OnRemove")
        errors = [l for l in lines if re.search(r"\] (error: |PANIC)", l) and not re.search(provoked, l)]
        self.result(not errors, "log.no_unexpected_errors", "none", " // ".join(errors) or "none")
        # hook.lua warns about failing hooks and gamemode functions
        warnings = [l for l in lines if "] warning: " in l and "boom_hook" not in l]
        self.result(not warnings, "log.no_unexpected_warnings", "none", " // ".join(warnings) or "none")
        malformed = [l for l in lines
                     if not re.match(r"\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(\.\d+)? \[(server|client|gameui)\] ", l)]
        self.result(lines and not malformed, "log.line_format", "timestamp and side on every line",
                    "%d lines, %d malformed" % (len(lines), len(malformed)))

    def run(self):
        config = os.path.join(self.mod, "cfg", "config.cfg")
        backup = config + ".luatest"
        # the run changes saved settings (gamemode), put the player's back afterwards
        if os.path.exists(config):
            shutil.copy2(config, backup)
        try:
            self.prepare()
            self.play()
        except TestError as error:
            self.result(False, "runner", "run to completion", error)
        finally:
            if self.game:
                self.game.close()
            self.clean()
            if os.path.exists(backup):
                os.replace(backup, config)
        self.evaluate()
        summary = "SUMMARY: %d passed, %d failed, %d skipped - %s" % (
            self.passed, self.failed, self.skipped, "FAILED" if self.failed else "OK")
        header = "HL2: Sandbox Lua tests, %s, maps: %s" % (time.strftime("%Y-%m-%d %H:%M:%S"), ", ".join(MAPS.values()))
        with open(self.results, "w", encoding="utf-8") as file:
            file.write("\n".join([header] + self.report + [summary]) + "\n")
        print("%s\nResults: %s\nLua log: %s" % (summary, self.results, self.log))
        return 1 if self.failed or not self.passed else 0


def main():
    if len(sys.argv) != 2 or not os.path.isfile(os.path.join(sys.argv[1], "hl2_launcher")):
        sys.exit("usage: test_lua.py <game folder, with hl2_launcher in it>")
    if running_games():
        sys.exit("hl2_launcher is already running. Close the game first.")
    return Run(os.path.abspath(sys.argv[1])).run()


if __name__ == "__main__":
    sys.exit(main())
