# Garry's Job: user guide

Practise a job interview inside Half-Life 2: Sandbox. Two or three AI interviewers, each with their own
personality, ask you up to 8 questions based on the job description and your resume. You answer by typing or by
speaking. At the end you get a grade from A to F and some advice.

- [Before you start](#before-you-start)
- [Your first interview](#your-first-interview)
- [Answering](#answering)
- [The menu](#the-menu)
- [Chairs and the computer](#chairs-and-the-computer)
- [Your grade](#your-grade)
- [If something goes wrong](#if-something-goes-wrong)
- [Advanced: changing the config](#advanced-changing-the-config)

## Before you start

This guide assumes the game and the addon are already installed. If they are not, follow "Setup" in
[README.md](README.md) first.

**You must be the host.** Start the map yourself. The interview does not work for people who join you, or on a
dedicated server.

**You need an API key.** The interviewers' questions come from an online AI service, which charges your account
for use. You need a key from OpenAI or DeepInfra:

1. Open the game folder, then `hl2sb\addons\garrys_job`.
2. Copy `garrys_job_keys.example.cfg` and name the copy `garrys_job_keys.cfg`.
3. Open the copy in Notepad and paste your key after the `=` of its service, without quotes:

   ```
   openai=your-key-here
   deepinfra=
   elevenlabs=
   ```

4. Save it. Check that Windows did not name it `garrys_job_keys.cfg.txt`.

One key is enough. An ElevenLabs key is only for voices and speech recognition; it cannot ask the questions.

> **Privacy.** Your job description, resume and answers are sent to the AI service you choose. Recordings of your
> voice go to the service chosen under **Your speech**. Leave out anything you do not want to send, such as your
> address or phone number. Never share `garrys_job_keys.cfg`: anyone who has it can spend your money.

## Your first interview

1. **Start a map.** Open the console and type `map sb_field`. Close the welcome message.
2. **Make a shortcut for the menu.** In the console, type `bind F4 gj_menu`. You only do this once.
3. **Spawn the interviewers.** Look at the floor near you, hold **Q**, open the **Entities** tab and click
   **Garry's Job: interviewer**. Do this two or three times, in different spots. You need at least two.
4. **Add chairs, if you like.** Spawn **Garry's Job: seat** for yourself and for each interviewer. Interviewers
   find a nearby chair and sit down by themselves.
5. **Open the menu** with **F4** and fill in two tabs:
   - **Job description**: paste the text of the job ad. Or paste a link to it and click **Fetch details**.
   - **Resume**: paste your resume as plain text.

   Both are saved by themselves and are still there next time.
6. **Choose your AI service.** In the **Interview** tab, the list at the top right must show the service you have
   a key for: `openai` or `deepinfra`.
7. **Press Start.** One interviewer greets you and asks the first question.

Only about the first 6,000 characters of the job description and of the resume are used in the interview (roughly
two pages each), so put the important parts first.

## Answering

Use whichever way you like, and switch at any time:

| How | What to do |
|---|---|
| In the menu | Type in the box at the bottom of the **Interview** tab and press Enter |
| In the chat | Press **Y**, type and press Enter |
| By voice | Hold your talk key, speak, and let go to send |

**Give your whole answer in one message.** Each message counts as a full answer, and the next question follows.
Answers can be up to about 2,000 characters.

### Answering by voice

1. In the console, type `bind v +gj_talk`. You can use another key instead of V.
2. In the menu, set **Your speech** to a service you have a key for. **It starts on `deepinfra`, so if you only
   have an OpenAI key, change it to `openai`.**
3. During the interview, hold **V**. "Recording..." appears while you speak. Let go to send.

One recording can be 30 seconds at most; at 30 seconds it is sent by itself. After a few seconds the chat shows
"You said: ..." with what was understood, and that text is your answer. The game uses the microphone that is set
as the default in Windows.

## The menu

Open it with `gj_menu` in the console, or the key you chose.

**Interview** tab:

- **Start** begins the interview.
- **Pause / go on** stops it for a moment. The line being spoken is said again from the start when you go on.
- **Stop** ends it early. You still get a grade if you answered at least once.
- **Restart** throws the current interview away, without a grade, and starts a new one.
- **Their voice** is how the interviewers sound. `windows` is free and needs no setup (on Linux it is
  eSpeak NG, from the `espeak-ng` package). `deepinfra` and
  `elevenlabs` cost money and need their key. The other three need extra programs; see
  [README.md](README.md).
- **Your speech** is the service that turns your voice into text.
- Below that you see the question number, who is interviewing you, and everything said so far.

**Job description** and **Resume** are what the interviewers know about the job and about you.

**History** keeps your last 30 interviews. Click one to read its grade, advice and transcript.

## Chairs and the computer

- **To sit**, look at a chair and press **E**. Press **E** again to get up.
- **For a coding question**, spawn **Garry's Job: computer** and press **E** on it. Write your code and click
  **Submit to interviewers**. Only about the first 1,900 characters are submitted. The code is not run; the
  interviewers only read it.
- **Interviewers can be killed.** One that dies leaves the interview and the others carry on. If all of them are
  gone, the interview ends without a grade.

## Your grade

The interview ends after you answer the last question, or when you press **Stop**. A few seconds later the grade
and the advice appear in the chat and in the menu, and are kept in **History**.

The grade is an AI's opinion of a practice talk. Use the advice, but do not read it as a prediction of how a real
employer would decide.

## If something goes wrong

| What you see | What to do |
|---|---|
| "Spawn at least 2 interviewers first" | Spawn more from **Q**, **Entities** |
| "no openai key in ..." (or deepinfra) | Check the name and contents of `garrys_job_keys.cfg`, or pick the other service in the menu |
| "the key was refused" | The key is wrong, or was deleted. Make a new one and paste it in again |
| "HTTP 429", or a message about credits or quota | Your account has no credit left, or you are going too fast. Check your account on the service's website |
| "AI error: ..." in the middle of an interview | Press **Pause / go on** twice to try again |
| "could not understand the recording" | Read the reason after it. Check **Your speech** and its key, or type the answer |
| "no microphone could be opened" | Set a default microphone in Windows, and allow desktop apps to use it in the Windows privacy settings |
| "nothing was heard" | Check that the right microphone is the Windows default and is not muted |
| "sb_extras.dll is not installed" | You can still interview by text. For voices, gestures and voice answers, see Setup in the README |
| The voice changed to Windows voices | The voice you chose failed. The chat says why |
| "Fetch details" finds nothing | Some sites need a login or cannot be read this way. Copy and paste the job ad |
| Nothing happens when you press Start | Make sure you started the map yourself |

---

## Advanced: changing the config

You do not need this part for normal use. The service, the voices and the speech input are in the menu. The rest is
in one text file:

```
hl2sb\addons\garrys_job\lua\game\shared\gj_config.lua
```

### How to edit it safely

1. Make a copy of the file first and keep it outside the `addons` folder.
2. Open the file in a text editor such as Notepad or Notepad++.
3. Change only the values. Keep the quotes around text, the comma after each entry, and every `{` and `}`.
   Anything after `--` is a note and does nothing.
4. Save, then load the map again, for example `map sb_field`. `gj_reload` does **not** read this file.

If Garry's Job stops working after an edit, look in the console for a red message that names `gj_config.lua`. It is
usually a missing comma or quote. If you cannot find it, put your copy back.

**Never put an API key in this file.** Keys belong in `garrys_job_keys.cfg` only.

### Length of the interview

```lua
interview = {
  min_interviewers = 2,
  max_interviewers = 3,
  max_questions = 8,
},
```

`max_questions = 4` makes a quick practice. `min_interviewers = 1` allows a one-to-one interview. More questions
cost more.

### Personalities

Look for `personalities`. Each one has a name, a usual face and a description that the AI follows:

```lua
{ name = "The Recruiter", emotion = "happy",
  traits = "friendly, asks about motivation, teamwork and salary expectations" },
```

Add your own, or change or delete the ones there. `emotion` must be `neutral`, `happy`, `sad`, `angry`,
`surprised` or `skeptical`. Interviewers get the personalities in turn, starting from a random one, so to be sure
of meeting a certain one, delete the others. First names are in `names`.

### AI models

Look for `llm`, then `providers`. Change `model` to another chat model of the same service, for example a cheaper
or a better one. The name must be written exactly as the service writes it.

Different models accept different settings. If a new model gives an "HTTP 400" error, the `extra` line is a likely
cause: try `extra = {},`. If answers are cut off, raise `max_tokens`.

### Voices

Look for `voice`. Each service has a list of five voices, one for each interviewer model:

- `windows`: `rates` is the speaking speed, where 0 is normal, below 0 slower and above 0 faster.
- `deepinfra`: names of Kokoro voices.
- `elevenlabs`: voice ids from your ElevenLabs account. The ids that come with the addon may be refused on a free
  account; replace them with ids of voices your account may use.

In `npc`, `models`, the number after `voice =` says which of the five voices each model uses.

### Speech recognition

Look for `speech_to_text`. `max_seconds` is the longest recording. Longer recordings take longer to send and cost
more.

`local` recognises speech on your own PC, for free and without sending your voice anywhere. It needs a separate
program; the steps are in [README.md](README.md) under "Your answers: speech to text". It also needs
`sb_http_allow_local 1` in the console, every time you start the game. Set it back to 0 before you join someone
else's server, because it lets that server's scripts reach programs on your PC.

### Why a setting seems to be ignored

- **The menu wins.** Once you have changed the service, the voice or the speech input in the menu, your choices are
  saved, and `provider` and `backend` in the config are no longer used. Change them in the menu.
- **You edited another copy.** Edit the file in the game folder, not in the downloaded source code.

### Your saved files

These are in `hl2sb\data\garrys_job`, which appears after something is first saved:

| File | What it is |
|---|---|
| `resume.md`, `desc.md` | Your resume and the job description |
| `code.txt` | The code from the computer |
| `history.json` | Past interviews |
| `settings.json` | Your choices in the menu |

You can edit the two `.md` files by hand while the game runs; then type `gj_reload` in the console. To forget your
choices or your history, close the game and delete that file.

### Console commands

| Command | What it does |
|---|---|
| `gj_menu` | Opens the menu |
| `gj_start`, `gj_pause`, `gj_stop`, `gj_restart` | The same as the buttons |
| `gj_editor` | Opens the code editor without a computer |
| `gj_reload` | Reads your saved files again |
| `gj_do wave` | Makes all interviewers do something. Also `nod`, `shake_head`, `shrug`, `thumbs_up`, `take_seat`, `stand_up`, or an emotion such as `happy` |
