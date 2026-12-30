# Garry's Job

Live job interviews in Half-Life 2: Sandbox. Spawn interviewers, chairs and a computer from the spawn menu
(scripted entities), open the menu with `gj_menu` (try `bind F4 gj_menu`), press Start and answer in chat.
Listen server only, and only the host can use it: the AI costs the host's money.

Nothing here has been run yet, neither in the game nor the bridge.

## Setup

1. Install the content (`scripts/hl2sb/install_content.ps1`), so the addon is in `hl2sb/addons/garrys_job`.
2. A voice: see below. Without any, set up nothing and Windows voices are used.
3. Keys: copy `garrys_job_keys.example.cfg` to `garrys_job_keys.cfg` in the installed addon folder and fill in
   `openai=` and/or `deepinfra=`. Pick the provider in the menu. Never put a key in a Lua or JSON file.
4. Start `bridge/start_bridge.cmd` and leave the window open. It says which voice engines it found.
5. In the game console: `sb_http_allow_local 1` (the game refuses local addresses otherwise).
6. Spawn at least two interviewers, a chair or three, then `gj_menu` and Start.

## Voices

The bridge uses `backend` of `bridge/bridge_config.json` (default `kitten`). If it is missing or fails, it goes
down `fallback` (kitten, piper, espeak, sapi), then the interview is text only. The bridge window and the game
chat say which engine is used and why. `deepinfra` and `openai` cost money and are only used when set as
`backend`. Restart the bridge after a change. An engine that failed `max_restarts` times, or a Kitten model that
could not load, stays off until the bridge is restarted.

### Kitten TTS (default)

Needs Python 3.10 to 3.12: the `misaki` package it depends on does not allow 3.13. In a command prompt:

    py -3.12 -m venv "%USERPROFILE%\garrys_job_venv"
    "%USERPROFILE%\garrys_job_venv\Scripts\python" -m pip install https://github.com/KittenML/KittenTTS/releases/download/0.8.1/kittentts-0.8.1-py3-none-any.whl

Then make it fetch everything once, before the first interview (the model, and possibly a spaCy language
package that `misaki` installs by itself):

    "%USERPROFILE%\garrys_job_venv\Scripts\python" -c "from kittentts import KittenTTS; KittenTTS('KittenML/kitten-tts-nano-0.8-int8').generate('Hello.', voice='Jasper')"

- Model `kitten.model`: `KittenML/kitten-tts-nano-0.8-int8` (15M parameters, 25 MB file), the lightest
  documented one. Users have reported problems with the int8 file: if it fails or sounds wrong, use
  `KittenML/kitten-tts-nano-0.8-fp32` (56 MB). `...micro-0.8` (41 MB) and `...mini-0.8` (80 MB) are larger.
- Voices: Bella, Jasper, Luna, Bruno, Rosie, Hugo, Kiki, Leo. 24000 Hz. CPU only. Models are Apache-2.0.
- Memory while running is NOT known. 25 MB is the file, not the RAM; Python, onnxruntime and spaCy come on top.
  Watch the Task Manager on the first run. The newer Kitten TTS 2 (`pip install kittenml`) is not used: that
  package pulls in PyTorch, a third-party test reported 1.1 to 1.2 GB peak for its small models, and KittenML
  itself says 40 to 50 MB for Pico; neither was checked.
- Not confirmed: whether the plain install also downloads PyTorch (through `spacy-curated-transformers`), and
  whether the int8 model works with the 0.8.1 package.
- A lighter install that KittenML documents, also untried: `pip install --no-deps kittenml`, then
  `onnxruntime espeakng_loader phonemizer soundfile numpy huggingface_hub`. The worker accepts either package.

### Piper

1. Get `piper_windows_amd64.zip` from the releases of https://github.com/rhasspy/piper (archived in 2025, the
   old program still has what is needed) and unpack it to `%USERPROFILE%\piper`, so that
   `%USERPROFILE%\piper\piper.exe` exists.
2. Get a voice from https://huggingface.co/rhasspy/piper-voices: `en_US-libritts_r-medium.onnx` AND
   `en_US-libritts_r-medium.onnx.json`, both into the same folder. It has many speakers.
3. `piper.path`, `piper.model` and five numbers in `piper.speakers` are in the config. One piper stays running
   (`--json-input`, one line a sentence).

### eSpeak NG and Windows voices

eSpeak NG (https://github.com/espeak-ng/espeak-ng/releases): set `espeak.path` if it is not in
`C:\Program Files\eSpeak NG`. `sapi` needs nothing; with one installed English voice only the speed differs
between interviewers.

## Settings

Models, sequences, mouth flexes, emotions, personalities, the LLM models and limits are in
`lua/game/shared/gj_config.lua`. Port changes go there and in `bridge_config.json`.

## Console

`gj_menu`, `gj_editor`, `gj_start`, `gj_stop` (ends and grades), `gj_restart`, `gj_pause`, `gj_reload`
(read the saved files again), `gj_do <gesture|emotion|take_seat|stand_up>`, `gj_play <url or sound below sound/>`
(lip sync test).

Saved data is in `hl2sb/data/garrys_job/`: `desc.md`, `resume.md`, `code.txt`, `history.json`, `settings.json`.
You can edit the `.md` files by hand (then `gj_reload`).

## Known limits

- Without the bridge the interview still runs as chat text, but the menu cannot show or send anything.
- While the bridge runs and `sb_http_allow_local` is 1, Lua of any server you join, and any program on this PC,
  can read the mailbox (job description, resume, transcript) and use the voices, including a paid one if that
  is the backend. Close the bridge and set it back to 0 afterwards. Keys are never in the mailbox.
- Fetch details cannot read pages that need JavaScript or a login.
- NPCs walk in straight lines with a simple way round obstacles. No path finding, no doors.
- Interviewers have no collision with players. They are not saved with sandbox saves.
- Chair and sitting positions depend on the models; adjust `seat` in the config.
- OGG audio gets generic mouth movement; only PCM WAV is measured.
- Pause stops the current line and says it again from the start.
- Shared NPC memory is a draft: a table (`GJ.Memory`) with notes the model writes, not saved between maps.

What the engine would need to make the helper unnecessary: `PENDING-LUA.md`.
