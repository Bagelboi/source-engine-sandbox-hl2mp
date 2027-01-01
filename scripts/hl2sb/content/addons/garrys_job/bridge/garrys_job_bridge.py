#!/usr/bin/env python3
"""Garry's Job bridge for Linux: what garrys_job_bridge.ps1 is on Windows. An
optional small HTTP helper on this computer only, for the voices that are programs
of their own: Kitten TTS, Piper and eSpeak NG.

    POST /speech {voice,text,engine}  queues a WAV, answers {id,status}
    GET  /speech/<id>                 {status: pending|done|failed, error, engine, loading}
    GET  /a/<id>.wav                  the WAV

Everything needs the header X-GJ-Bridge, which a web page cannot send to another
origin without a preflight, and no CORS header is ever answered.

Voices: the engine asked for, then the others of "fallback". Needs nothing but
Python 3.8. Settings: bridge_config.linux.json, or the file given as argument.
"""
import json
import os
import queue
import re
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
KNOWN = ("kitten", "piper", "espeak")
MAX_BODY = 8 * 1024
MAX_TEXT = 1500


class Problem(Exception):
    """An engine did not speak. fatal: do not try it again in this run."""

    def __init__(self, why, fatal=False):
        super().__init__(why)
        self.fatal = fatal


def expand(path):
    path = os.path.expanduser(os.path.expandvars(str(path)))
    return path if not path or os.path.isabs(path) else os.path.join(HERE, path)


def program(path):
    """A path, or the name of a program on PATH. None when it is not there."""
    path = str(path)
    if "/" not in path and "$" not in path:
        return shutil.which(path)
    path = expand(path)
    return path if os.path.isfile(path) and os.access(path, os.X_OK) else None


class Process:
    """A program that stays loaded: a line in, a line out."""

    def __init__(self, command):
        self.process = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        cwd=os.path.dirname(command[0]))
        self.lines = queue.Queue()
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        for line in self.process.stdout:
            self.lines.put(line.decode("utf-8", "replace").strip())
        self.lines.put(None)

    def alive(self):
        return self.process.poll() is None

    def send(self, value):
        self.process.stdin.write(json.dumps(value).encode() + b"\n")
        self.process.stdin.flush()

    def line(self, deadline):
        try:
            line = self.lines.get(timeout=max(0.0, deadline - time.monotonic()))
        except queue.Empty:
            raise Problem("it took too long") from None
        if line is None:
            raise Problem("the program ended")
        return line

    def stop(self):
        try:
            self.process.stdin.close()
            self.process.wait(1)
        except (OSError, subprocess.TimeoutExpired):
            self.process.kill()
            self.process.wait()


class Bridge:
    def __init__(self, config):
        self.config = config
        self.port = int(config["port"])
        self.backend = config.get("backend") if config.get("backend") in KNOWN else "kitten"
        self.restarts = int(config["max_restarts"])
        self.chain = list(dict.fromkeys([self.backend] + [n for n in config["fallback"] if n in KNOWN]))
        self.folder = tempfile.mkdtemp(prefix="garrys_job_bridge_")
        self.lock = threading.Lock()
        self.jobs = {}
        self.queue = queue.Queue()
        self.note = ""
        self.failures = dict.fromkeys(KNOWN, 0)
        self.disabled = dict.fromkeys(KNOWN, "")
        self.processes = {}

    # -- engines, used by the speaking thread only -------------------------------

    def problem(self, name):
        """'' when the engine looks usable, else why not."""
        if self.disabled[name]:
            return self.disabled[name]
        config = self.config[name]
        if name == "kitten":
            if not program(config["python"]):
                return "no Python at kitten.python"
            if not re.fullmatch(r"[A-Za-z0-9._/-]+", config["model"]):
                return "bad kitten.model"
        elif name == "piper":
            if not program(config["path"]):
                return "piper not found"
            if not os.path.isfile(expand(config["model"])):
                return "piper voice model not found"
            if not os.path.isfile(expand(config["model"]) + ".json"):
                return "piper voice .onnx.json not found"
        elif not program(config["path"]):
            return "eSpeak NG not found"
        return ""

    def voice(self, name, number):
        voices = self.config[name]["speakers" if name == "piper" else "voices"]
        if not voices:
            raise Problem("no voices for %s in the config" % name)
        return voices[(number - 1) % len(voices)]

    def stop_engine(self, name):
        process = self.processes.pop(name, None)
        if process:
            process.stop()

    def persistent(self, name, job):
        """The loaded engine, started when it is not running."""
        process = self.processes.get(name)
        if process and not process.alive():
            self.stop_engine(name)
            process = None
        if process:
            return process
        config = self.config[name]
        if name == "piper":
            command = [program(config["path"]), "--model", expand(config["model"]), "--json-input",
                       "--output_dir", self.folder]
            process = self.processes[name] = Process(command)
            return process

        print("kitten: loading %s..." % config["model"])
        job["loading"] = True
        process = self.processes[name] = Process(
            [program(config["python"]), "-u", os.path.join(HERE, "kitten_worker.py"), config["model"]])
        deadline = time.monotonic() + 300
        try:
            while True:
                answer = self.answer(process.line(deadline))
                if answer.get("ready"):
                    return process
                if answer.get("error"):
                    raise Problem(str(answer["error"]))
        except Problem as problem:
            # a model that cannot load is not tried again
            raise Problem(str(problem), fatal=True) from None
        finally:
            job["loading"] = False

    @staticmethod
    def answer(line):
        try:
            value = json.loads(line)
        except ValueError:
            return {}
        return value if isinstance(value, dict) else {}

    def speak(self, name, job):
        voice = self.voice(name, job["number"])
        if name == "espeak":
            if not re.fullmatch(r"[A-Za-z0-9+_-]+", voice["voice"]):
                raise Problem("bad espeak voice name in the config")
            command = [program(self.config[name]["path"]), "-v", voice["voice"], "-p", str(int(voice["pitch"])),
                       "-s", str(int(voice["speed"])), "-b", "1", "--stdin", "-w", job["file"]]
            try:
                done = subprocess.run(command, input=job["text"].encode(), timeout=30)
            except subprocess.TimeoutExpired:
                raise Problem("it took too long") from None
            if done.returncode:
                raise Problem("it ended with code %d" % done.returncode)
            return

        process = self.persistent(name, job)
        if name == "piper":
            # piper prints the path of each file it wrote
            process.send({"text": job["text"], "speaker_id": int(voice), "output_file": job["file"]})
            process.line(time.monotonic() + 90)
            return
        process.send({"id": job["id"], "text": job["text"], "voice": str(voice),
                      "speed": float(self.config[name]["speed"]), "out": job["file"]})
        deadline = time.monotonic() + 120
        while True:
            answer = self.answer(process.line(deadline))
            if answer.get("id") == job["id"]:
                if not answer.get("ok"):
                    raise Problem(str(answer.get("error")))
                return

    def run_job(self, job):
        reasons = []
        for name in dict.fromkeys([job["first"]] + self.chain):
            problem = self.problem(name)
            if not problem:
                job["engine"] = name
                try:
                    self.speak(name, job)
                    repair_wav(job["file"])
                    self.failures[name] = 0
                    instead = "" if name == job["first"] else " instead of %s (%s)" % (job["first"], "; ".join(reasons))
                    self.set_note("using %s%s" % (name, instead))
                    job["status"] = "done"
                    return
                except Exception as error:  # whatever it was, the next engine may work
                    problem = str(error) or type(error).__name__
                    print("%s failed: %s" % (name, problem))
                    self.failures[name] += 1
                    # it may still be busy with this text
                    self.stop_engine(name)
                    if getattr(error, "fatal", False) or self.failures[name] >= self.restarts:
                        self.disabled[name] = "given up: " + problem
            reasons.append("%s: %s" % (name, problem))
        job["engine"] = ""
        job["error"] = "no voice engine worked (%s)" % "; ".join(reasons)
        self.set_note(job["error"])
        job["status"] = "failed"

    def set_note(self, note):
        if note != self.note:
            print("voice: " + note)
        self.note = note

    def work(self):
        while True:
            try:
                job = self.queue.get(timeout=10)
            except queue.Empty:
                job = None
            if job:
                self.run_job(job)
            old = time.monotonic() - 60 * float(self.config["keep_minutes"])
            with self.lock:
                for job in [j for j in self.jobs.values() if j["status"] != "pending" and j["made"] < old]:
                    del self.jobs[job["id"]]
                    remove(job["file"])

    # -- requests, from any thread -----------------------------------------------

    def new_speech(self, number, text, first):
        """The job's id, or None when there are too many."""
        with self.lock:
            if len(self.jobs) >= 200 or self.queue.qsize() >= 8:
                return None
            name = uuid.uuid4().hex
            job = {"id": name, "status": "pending", "error": "", "engine": "", "loading": False, "number": number,
                   "first": first if first in KNOWN else self.backend, "made": time.monotonic(),
                   "text": re.sub(r"[\x00-\x1f]+", " ", text), "file": os.path.join(self.folder, name + ".wav")}
            self.jobs[name] = job
            self.queue.put(job)
            return name

    def find(self, name):
        with self.lock:
            return self.jobs.get(name)

    def close(self):
        for name in list(self.processes):
            self.stop_engine(name)
        shutil.rmtree(self.folder, ignore_errors=True)


def remove(path):
    try:
        os.remove(path)
    except FileNotFoundError:
        pass


def repair_wav(path):
    """Streamed WAVs leave the lengths empty: fill them in."""
    if not os.path.isfile(path):
        raise Problem("no audio was made")
    with open(path, "rb") as file:
        data = bytearray(file.read())
    if len(data) <= 44 or data[:4] != b"RIFF":
        raise Problem("the result is not a WAV file")
    struct.pack_into("<I", data, 4, len(data) - 8)
    at = 12
    while at + 8 <= len(data):
        size, left = struct.unpack_from("<I", data, at + 4)[0], len(data) - at - 8
        if data[at:at + 4] == b"data":
            if size == 0 or size > left:
                struct.pack_into("<I", data, at + 4, left)
            break
        at += 8 + size + size % 2
    with open(path, "wb") as file:
        file.write(data)


def handler(bridge):
    hosts = ("localhost:%d" % bridge.port, "127.0.0.1:%d" % bridge.port)

    class Handler(BaseHTTPRequestHandler):
        timeout = 15

        def log_message(self, *_):
            pass

        def send(self, code, data, kind="application/json; charset=utf-8"):
            if not isinstance(data, bytes):
                data = json.dumps(data).encode()
            self.send_response(code)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def refused(self):
            if (self.headers.get("Host") in hosts and not self.headers.get("Origin")
                    and self.headers.get("X-GJ-Bridge") == "1"):
                return False
            self.send(403, {"error": "refused"})
            return True

        def do_GET(self):
            if self.refused():
                return
            if self.path == "/ping":
                self.send(200, {"ok": True, "backend": bridge.backend, "note": bridge.note})
                return
            speech = re.fullmatch(r"/speech/([0-9a-f]{32})", self.path)
            audio = re.fullmatch(r"/a/([0-9a-f]{32})\.wav", self.path)
            job = bridge.find((speech or audio).group(1)) if speech or audio else None
            if job and speech:
                self.send(200, {"status": job["status"], "error": job["error"], "engine": job["engine"],
                                "note": bridge.note, "loading": job["loading"]})
            elif job and job["status"] == "done":
                try:
                    with open(job["file"], "rb") as file:
                        data = file.read()
                except FileNotFoundError:
                    self.send(404, {"error": "no such audio"})
                    return
                self.send(200, data, "audio/wav")
            else:
                self.send(404, {"error": "no such audio" if audio else "no such job" if speech else "not found"})

        def do_POST(self):
            if self.refused():
                return
            if self.path != "/speech":
                self.send(404, {"error": "not found"})
                return
            try:
                length = int(self.headers.get("Content-Length", ""))
            except ValueError:
                length = -1
            if length < 0 or length > MAX_BODY:
                self.close_connection = True
                self.send(413, {"error": "too long"})
                return
            try:
                data = json.loads(self.rfile.read(length))
                text, number, engine = str(data["text"]), int(data["voice"]), str(data.get("engine") or "")
            except (ValueError, KeyError, TypeError, AttributeError):
                self.send(400, {"error": "bad request"})
                return
            if not text.strip() or len(text) > MAX_TEXT:
                self.send(400, {"error": "bad text"})
                return
            name = bridge.new_speech(number, text, engine)
            if name:
                self.send(200, {"id": name, "status": "pending"})
            else:
                self.send(429, {"error": "too many jobs"})

    return Handler


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "bridge_config.linux.json")
    with open(path, encoding="utf-8-sig") as file:
        bridge = Bridge(json.load(file))
    # ended like Ctrl+C: the engines stop and the files go
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    try:
        server = ThreadingHTTPServer(("127.0.0.1", bridge.port), handler(bridge))
        server.daemon_threads = True
        print("Garry's Job bridge on http://localhost:%d/. Ctrl+C stops it." % bridge.port)
        for name in bridge.chain:
            problem = bridge.problem(name)
            print("  %s: %s" % (name, "not usable, " + problem if problem else "found"))
        threading.Thread(target=bridge.work, daemon=True).start()
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        bridge.close()


if __name__ == "__main__":
    main()
