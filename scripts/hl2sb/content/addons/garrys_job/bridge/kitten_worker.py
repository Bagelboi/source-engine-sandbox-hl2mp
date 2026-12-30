"""Garry's Job: keeps one Kitten TTS model loaded and speaks jobs from the bridge.

    python -u kitten_worker.py <model id>

stdin:  one JSON object a line: {"id", "text", "voice", "speed", "out"}
stdout: {"ready": true} once the model is loaded, then {"id", "ok", "error"} a job
Writes 16 bit mono PCM WAV at 24000 Hz. Everything the libraries print goes to
stderr, so that stdout holds nothing but the answers.
"""
import json
import os
import sys
import wave

RATE = 24000


def load(model_id):
    # CPU only
    os.environ["CUDA_VISIBLE_DEVICES"] = ""
    try:
        from kittentts import KittenTTS  # the 0.8 wheel
    except ImportError:
        from kittenml import KittenTTS  # the newer package, ONNX models included
    return KittenTTS(model_id)


def speak(model, job):
    import numpy

    voice = str(job["voice"])
    speed = float(job.get("speed", 1.0))
    try:
        audio = model.generate(job["text"], voice=voice, speed=speed, clean_text=True)
    except TypeError:
        audio = model.generate(job["text"], voice=voice, speed=speed)
    audio = numpy.asarray(audio, dtype=numpy.float32).reshape(-1)
    if audio.size == 0:
        raise ValueError("the model made no audio")
    samples = (numpy.clip(audio, -1.0, 1.0) * 32767.0).astype("<i2")
    with wave.open(job["out"], "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(samples.tobytes())


def main():
    answers = sys.stdout
    sys.stdout = sys.stderr

    def answer(value):
        answers.write(json.dumps(value) + "\n")
        answers.flush()

    if len(sys.argv) != 2:
        answer({"ready": False, "error": "usage: kitten_worker.py <model id>"})
        return 2
    try:
        model = load(sys.argv[1])
    except Exception as error:  # not installed, no model, no memory
        answer({"ready": False, "error": "%s: %s" % (type(error).__name__, error)})
        return 1
    answer({"ready": True})

    while True:
        raw = sys.stdin.buffer.readline()
        if not raw:
            return 0  # the bridge closed the pipe
        job = {}
        try:
            job = json.loads(raw.decode("utf-8-sig"))
            speak(model, job)
            answer({"id": job["id"], "ok": True, "error": ""})
        except Exception as error:
            answer({"id": job.get("id", ""), "ok": False, "error": "%s: %s" % (type(error).__name__, error)})


if __name__ == "__main__":
    sys.exit(main())
