# Garry's Job

Live job interviews in Half-Life 2: Sandbox. Spawn interviewers, chairs and a computer from the spawn menu
(scripted entities), open the menu with `gj_menu` (try `bind F4 gj_menu`), press Start and answer by voice or
in chat. Listen server only, and only the host can use it: the AI costs the host's money.

The interviewers have 100 health. A dead one becomes a ragdoll, is removed after 10 seconds and leaves the
interview; the others go on, and it ends when none are left.

## Setup

1. Build and install `sb_extras.dll` (the repository's README, "Building"). Without it the interview is text
   only: no voices, gestures or push-to-talk.
2. Install the content (`scripts/hl2sb/install_content.ps1`), so the addon is in `hl2sb/addons/garrys_job`.
3. Keys: copy `garrys_job_keys.example.cfg` to `garrys_job_keys.cfg` in the installed addon folder and fill in
   `openai=`, `deepinfra=` and/or `elevenlabs=`. Pick the providers in the menu (the interviewers' questions
   come from `openai` or `deepinfra`). Never put a key in a Lua or JSON file.
4. To answer by voice: in the game console `bind v +gj_talk`, hold V while you speak, release to send.
5. Spawn at least two interviewers, a chair or three, then `gj_menu` and Start.

### On Linux

Everything here works there too. Where this page names a Windows file, use:

| Windows | Linux |
|---|---|
| `sb_extras.dll`, `install_content.ps1` | `sb_extras.so`, `install_content.py <game folder>` |
| the Windows voices (setting `windows`) | the voices of eSpeak NG, under the same setting. Install the `espeak-ng` package |
| `bridge/start_bridge.cmd`, `bridge_config.json` | `bridge/start_bridge.sh`, `bridge_config.linux.json` |
| `whisper/start_whisper.example.cmd` | `whisper/start_whisper.example.sh` |
| `%USERPROFILE%\garrys_job_venv\Scripts\python` | `$HOME/garrys_job_venv/bin/python` |
| `%USERPROFILE%\piper\piper.exe` | `$HOME/piper/piper`, from `piper_linux_x86_64.tar.gz` |

## Your answers: speech to text

Pick **Your speech** in the menu (or `speech_to_text.backend` in `lua/game/shared/gj_config.lua`). While the
key is held "Recording..." is shown. An answer is at most 30 s; it takes a few seconds to reach the server, up
to about 15 s for the longest. What was understood is shown in the chat and counts like a typed answer. When it
fails you are told why, and you type instead.

- `deepinfra` (default), `openai` and `elevenlabs`: paid, with the key of `garrys_job_keys.cfg`. Models are in
  the config (`openai/whisper-large-v3-turbo`, `gpt-transcribe`, `scribe_v3`).
- `local`: a [whisper.cpp](https://github.com/ggml-org/whisper.cpp) server on this PC, free. You get and
  start it yourself; the game starts no programs.
  1. Get a whisper.cpp build with `whisper-server.exe` and a model, for example `ggml-base.en.bin`.
  2. Copy `whisper/start_whisper.example.cmd` to `start_whisper.cmd`, set the two paths, run it and leave the
     window open. It listens on `127.0.0.1:8080` (change `speech_to_text.local.url` to match).
  3. In the game console: `sb_http_allow_local 1`.

## Their voices

Pick **Their voice** in the menu. The menu and the chat say which voice is in use; one that fails is replaced
by the Windows voices.

- `windows` (default): the installed Windows voices. Nothing to set up.
- `deepinfra`, `elevenlabs`: paid, spoken over HTTP with your key.
  ElevenLabs uses `eleven_flash_v2_5` and asks for `wav_22050` (44.1 kHz WAV needs their Pro plan or higher).
  Each interviewer has a voice id in `voice.elevenlabs.voices`; change them to any voices of your account. The
  ids there replace ElevenLabs' default voices, which end on December 31, 2026. They are Voice Library voices,
  which ElevenLabs is reported not to offer to free accounts over the API: on a free plan expect a refusal,
  or put ids of voices your account may use.
- `kitten`, `piper`, `espeak`: programs of their own, run by the optional bridge: start
  `bridge/start_bridge.cmd`, leave the window open, and `sb_http_allow_local 1`. It uses the engine picked in
  the menu, else the others of `fallback` in `bridge/bridge_config.json`.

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

### eSpeak NG

eSpeak NG (https://github.com/espeak-ng/espeak-ng/releases): set `espeak.path` if it is not in
`C:\Program Files\eSpeak NG`. With one installed English Windows voice only the speed differs between
interviewers.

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

- While `sb_http_allow_local` is 1, Lua of any server you join can reach programs on this PC, such as the
  bridge and whisper-server. Set it back to 0 afterwards. Keys stay on the server side.
- Fetch details cannot read pages that need JavaScript or a login.
- NPCs walk in straight lines with a simple way round obstacles. No path finding, no doors.
- Interviewers have no collision with players. They are not saved with sandbox saves.
- Chair and sitting positions depend on the models; `seat.model_yaw` in the config says which way a chair's
  front is when it is not the model's +X.
- A spoken line reaches the players a little after it is made (about a second for each 130 KB).
- Pause stops the current line and says it again from the start.
- Shared NPC memory is a draft: a table (`GJ.Memory`) with notes the model writes, not saved between maps.
