# Lua functions the engine lacks

For the Garry's Job addon. Each was looked for in the C++ and in the function reference and not found. None of
this has been built. "Workaround" names what it would remove; the code there carries a `PENDING-LUA.md #n`
comment.

## What it takes to drop the bridge

| Job of the bridge | Needed |
|---|---|
| Serve a WAV as a URL so it can be played | #1 alone |
| Carry long text between menu and server, tell the client things | #3 alone |
| Make the voice | #4 with built-in speech: no outside program. With #4 as a process runner, or for Kitten and Piper, an outside program is still needed |

With **#1, #3 and #4** the PowerShell helper is gone. A neural voice (Kitten, Piper) still needs its own program
and model files, unless a neural runtime (onnxruntime and a phonemiser) is built into the engine. #4 with
Windows speech in the engine would need nothing outside, but sounds like `sapi`.

A note on what already works: the **server** Lua state is opened with `luaL_openlibs`
(`game/shared/luamanager.cpp`), so it has `io` and `os`. `os.execute` can start a speech program today. It is
not used: it blocks the game while the command runs, shows a console window, cannot talk to a process that
stays loaded, and a script would still have no way to hear the result without #1 (short of writing files
below `sound/`). It also means any addon's server script can run programs on the host, which is worth knowing.

## 1. Play audio from bytes. Priority: high

- `sbaudio.PlayData{ data = <WAV or OGG bytes>, players =, pos =, entity =, volume =, delay = } -> id`
  (server), and `sound.PlayData( data, flags, callback )` (client).
- Plays audio a script holds, for example the answer of an `HTTP` POST to a speech API.
- Removes: the `GET /a/<id>.wav` route, and `playWav` in `lua/game/server/gj_speech.lua` fetching the file
  only for every client to fetch it again. With it the server could call DeepInfra or OpenAI speech directly.
- Where: `game/client/hl2sb/sb_audio.cpp` already decodes a byte string (`DecodeWav`, `DecodeOgg`) and writes a
  WAV into its cache: the client function is a small addition. The server one must send the bytes to clients;
  user messages hold 255 bytes (`game/server/hl2sb/sb_audio_server.cpp`), so it needs #3 or a chunked transfer.
  A client-only version already helps a listen server.
- Limits: the same as URLs (32 MB, 10 minutes, 16 loaded sounds, 6 per 10 s), `sb_audio_server` respected, a cap
  on bytes per second per client.

## 2. Loudness of a sound. Priority: medium

- `sbaudio.Envelope( data or "sound/...", stepsPerSecond ) -> { levels 0..1 }, seconds` (server and client), and
  `channel:GetLevel() -> 0..1` for a playing channel (client, as `IGModAudioChannel:GetLevel` in Garry's Mod).
- Removes: `GJ.ParseWav`, `measure`, `measureStep` in `gj_speech.lua` (WAV parsing and RMS in Lua, spread over
  ticks) and the fake mouth for OGG.
- Where: the decoders of `sb_audio.cpp`, moved to `game/shared` so the server has them.
- Limits: the same size and length caps; steps between 5 and 100.

## 3. Messages between client and server. Priority: high

- `sbnet.SendToServer( name, text )` (client), `sbnet.Send( ply or nil, name, text )` (server),
  `sbnet.Receive( name, function( ply, text ) end )` (both).
- Long text both ways, and events from server to client.
- Removes: the whole `/doc` mailbox; `publish`, `document`, `pull` in `gj_core.lua`; `GJC.Bridge`, `GJC.Send`
  and the polling in `gj_menu.lua`; `GJ.Tell` cutting text for `UTIL.ClientPrint`; the `KeyInput` trace in
  `gj_editor.lua` that guesses when the server saw a Use.
- Where: a new `game/shared/sb_net.cpp`. Server to client as user messages or `svc` data like other large
  transfers; client to server needs a client command with chunking, as `engine.RequestSandbox` is limited to
  8 words of 32 safe characters (`game/client/hl2sb/sb_client.cpp`).
- Limits: registered names only, at most 256 KB a message, rate limit per player, no code is ever run from a
  message, the receiver gets the sending player and must check it.

## 4. Speech, or a safe way to start a speech engine. Priority: medium

Either of:

- `sbtts.Speak{ text =, voice =, rate =, entity =, done = function( seconds, levels ) end }` (server) using
  Windows speech in C++, to memory, then #1 and #2. Nothing outside the game. Also `sbtts.Voices() -> names`.
- `sbproc.Start( name, onLine, onExit ) -> handle`, `handle:Write( line )`, `handle:Kill()` (server): runs a
  program in the background with pipes, without a window.
- Removes: the job queue and engine handling of `bridge/garrys_job_bridge.ps1`, and `poll` in `gj_speech.lua`.
- Where: a new `game/server/hl2sb/sb_speech.cpp`, with the thread and frame callback pattern of the HTTP queue
  behind `game/shared/lhttp.cpp`.
- Limits: `sbproc` must only start programs named in a file the player edits by hand, never a path or arguments
  from a script; off by default with a console variable scripts cannot set; children are killed at map change
  and quit; never in the client state. Text to `sbtts` is length limited and SAPI XML is not interpreted.

## 5. One-shot gestures. Priority: low

- `sbox.PlayGesture( ent, sequence, weight?, blendIn?, blendOut? ) -> seconds` (server).
- A layer of `sbox.SetLayer` loops until it is emptied; there is no fade.
- Removes: `npc.gestureend` in `gj_npc.lua`.
- Where: `game/server/hl2sb/sb_sandbox.cpp`, `CSandboxAnimated::SetAnimation` with `m_bLooping = false` and
  blend times.
- Limits: the layer and sequence checks `SetLayer` already does.

## 6. A removal callback for scripted entities. Priority: low

- `function ENT:OnRemove() end` (server and client), as in Garry's Mod.
- Removes: the per tick `IsValid` checks that clean up figures and seats (`removeNPC` in `gj_npc.lua`, `think`
  in `gj_seats.lua`).
- Where: `game/shared/basescripted.cpp`, `UpdateOnRemove`.
- Limits: errors must not stop the removal; no spawning of the same class from inside it.

# DON'T IMPLEMENT OR ADD (JUST KEEPING HERE FOR DOCUMENTATION'S SAKE)
## 7. Sitting without a vehicle. Priority: low 

- `ply:Sit( pos, ang, parent? )`, `ply:StandUp()`, `ply:IsSitting()` (server). No `EnterVehicle` or sit
  function is bound in `game/server/lplayer.cpp`.
- Removes: the invisible `prop_vehicle_prisoner_pod` of `gj_seats.lua`, its delayed entry (a script cannot clear
  `m_afButtonPressed`, so the same +use would leave again) and the eye height arithmetic.
- Where: `game/server/lplayer.cpp` and `game/server/hl2mp/hl2mp_player.cpp`.
- Limits: standing up must find a free spot; released on death, disconnect and removal of the parent.

## 8. Scripted entities with a face and layers. Priority: low

- `ENT.__factory = "CBaseFlex"`: a scripted entity with `sbox.SetLayer` and `SetFlexWeight`.
- Only `CBaseAnimating` and `CBaseTrigger` are registered (`luasrc_loadscripted` in
  `game/shared/luamanager.cpp`), and a `CBaseAnimating` has neither flexes nor layers.
- Removes: the split into the `gj_interviewer` brain and an `sb_animated` figure.
- Where: a second class next to `CBaseScripted` in `game/shared/basescripted.cpp`, and `luamanager.cpp`.
- Limits: none beyond those of scripted entities.

## 9. Path finding. Priority: low

- `navmesh.FindPath( from, to, maxLength ) -> { Vector, ... }` (server). No navigation library is opened in
  `game/shared/lsrcinit.cpp`.
- Removes: the straight line walking and detours of `step` in `gj_npc.lua`.
- Where: a new library over the map's nav mesh (`game/server/nav_mesh.h`) or the AI node graph; which of the two
  this build has was not checked, and maps without the data would still need the fallback.
- Limits: a bounded search, a few calls per tick.
