"""Starts the game on Linux and sends it console commands, for test_lua.py and
test_mp.py. The commands go through a named pipe (the -cmdpipe option of the game)."""
import os
import subprocess
import tempfile
import time


class TestError(Exception):
    pass


def running_games():
    """Process ids of games that are already open."""
    found = []
    for pid in os.listdir("/proc"):
        try:
            if pid.isdigit() and os.path.basename(os.readlink("/proc/%s/exe" % pid)) == "hl2_launcher":
                found.append(int(pid))
        except OSError:
            pass
    return found


def read_text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as file:
            return file.read()
    except FileNotFoundError:
        return ""


# what tells the runners, in the logs, that the scripts of a map have run
HELLO = 'print("hello from " .. (_CLIENT and "client" or "server"))\n'


def hello_script(mod):
    """Writes the script that prints HELLO. Returns its path, to be removed."""
    folder = os.path.join(mod, "lua", "game", "shared")
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, "lua_test_hello.lua")
    with open(path, "w") as file:
        file.write(HELLO)
    return path


class Game:
    def __init__(self, folder, arguments, output):
        self.pipes = tempfile.mkdtemp(prefix="hl2sb_test_")
        pipe = os.path.join(self.pipes, "commands")
        os.mkfifo(pipe, 0o600)
        # so that writing never waits, and never fails for want of a reader
        self.pipe = os.open(pipe, os.O_RDWR | os.O_NONBLOCK)
        # the renderer needs X11, see play_sandbox.sh
        environment = dict(os.environ, SDL_VIDEODRIVER="x11")
        with open(output, "wb") as log:
            self.process = subprocess.Popen(
                ["./hl2_launcher", "-game", "hl2sb", "-windowed", "-novid", "-nomouse", "-cmdpipe", pipe] + arguments,
                cwd=folder, env=environment, stdin=subprocess.DEVNULL, stdout=log, stderr=log)

    def exited(self):
        return self.process.poll() is not None

    def send(self, command, wait=0.0):
        """Sends one line, gives the game a moment to run it, then waits."""
        if self.exited():
            raise TestError("the game exited before: " + command)
        os.write(self.pipe, command.encode() + b"\n")
        time.sleep(0.2 + wait)

    def close(self):
        """Ends the game if it still runs."""
        if not self.exited():
            self.process.kill()
        self.process.wait()
        os.close(self.pipe)
        os.remove(os.path.join(self.pipes, "commands"))
        os.rmdir(self.pipes)
