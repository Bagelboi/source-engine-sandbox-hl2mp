# HL2: Sandbox on the Source Engine, built with MinGW

A fork of [Source Engine: Community Edition](https://github.com/SourceEngine-CommunityEdition/source) that

- builds and runs **Half-Life 2: Deathmatch** (`hl2mp`) as a 64-bit Windows game with **MinGW-w64**, without Visual Studio, and as a 64-bit [Linux game](#linux);
- runs **without Steam**: a small stub (`stub_steam`) takes the place of `steam_api.dll`;
- adds **Half-Life 2: Sandbox** (`hl2sb`), a sandbox mode scripted in **Lua**, merged from the [hl2sb](https://github.com/Bagelboi/hl2sb-src-ai) mod and extended in the style of Garry's Mod.

It is a hobby project for learning and private play. It is not affiliated with or endorsed by Valve or Facepunch, and it must not be sold or used commercially. **No game assets are included**; see [What you need](#what-you-need).

## What the sandbox has

- A spawn menu (hold **Q**) with props, ragdolls, NPCs, weapons, scripted entities, saves and tools, with a picture of each model.
- Garry's Mod's prop categories, showing what you have installed, and **All models**: every installed model by folder, with a search box. Counter-Strike: Source and Garry's Mod props appear when their files are there.
- Models without physics get a box body, or become effects: scenery that only the physics gun can move (green halo).
- A physics gun, which also carries NPCs, and a tool gun. Tools: weld, axis, ball socket, rope, elastic, no-collide, remover, colour, freeze/weight, NPC spawner, thruster, wheel, button, balloon, hoverball, dynamite, light, trail, duplicator, animation.
- The animation tool: right-click a ragdoll or NPC to stand it up, then play its animations from a list, on up to 16 layers at once.
- Undo, clean up, **Remove everything** (corpses and debris too), and saving and loading of what you built.
- Lua 5.1 on the server, the client and in the main menu, with scripted weapons, entities, gamemodes and addons. Client Lua is sandboxed: no `os`, `io` or native libraries.
- Messages between server and client scripts. With the optional `sb_extras` module also sounds from bytes, loudness, Windows speech and one-shot gestures and microphone recording.

Multiplayer works on a local network, without Steam: see [Playing with friends](#playing-with-friends). So far it has been tested with two copies of the game on one PC, not yet between two computers.

## What you need

### To build

- Windows, 64-bit
- [MSYS2](https://www.msys2.org) with the UCRT64 toolchain. In an MSYS2 shell:

  ```bash
  pacman -S mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-libjpeg-turbo mingw-w64-ucrt-x86_64-libpng mingw-w64-ucrt-x86_64-opus mingw-w64-ucrt-x86_64-libvorbis
  ```

- Python 3 and Git

### To run: assets you must supply

| What | Where to get it | Needed? |
|---|---|---|
| HL2: Deathmatch (legacy beta) files | Your own copy of *Half-Life 2: Deathmatch* on Steam. Its folder holds both `hl2` and `hl2mp`. | Required |
| HL2: Sandbox content (maps `sb_field` and `sb_wasteland`, base Lua, materials) | The `content` folder of [hl2sb-src-ai](https://github.com/Bagelboi/hl2sb-src-ai) | Required for the sandbox |
| Garry's Mod 9 files, in a folder named `gmod9` | Your own copy | Optional: tool models, footstep sounds and more props (its Counter-Strike props too, if the pack has them) |

Steam is only needed to download Half-Life 2: Deathmatch, not to play this build. Garry's Mod 9 packs often also contain Counter-Strike files and mods by other people. All of these assets belong to their owners: do not commit them here or pass them on without permission.

## Building

Get the source with its submodules:

```bash
git clone --recurse-submodules <address of this repository>
cd source
```

> **Note:** the `ivp` submodule points to a commit with a physics fix that is not in the upstream `source-ivp` repository. If Git cannot find that commit, `.gitmodules` has to point to a fork of `source-ivp` that contains it.

The engine and the sandbox are configured separately. In Git Bash, from the repository folder:

```bash
export PATH=/c/msys64/ucrt64/bin:$PATH

# the engine and Half-Life 2: Deathmatch
python waf configure -T release --build-games=hl2mp --enable-opus \
  --check-c-compiler=gcc --check-cxx-compiler=g++ \
  -o ../build-hl2mp --prefix=../install-hl2mp
python waf install

# the sandbox: only its client.dll and server.dll
export WAFLOCK=.lock-waf_hl2sb
python waf configure -T release --build-games=hl2sb \
  --check-c-compiler=gcc --check-cxx-compiler=g++ \
  -o ../build-hl2sb --prefix=../install-hl2sb
python waf build --targets=client,server
unset WAFLOCK
```

The first build of everything takes a while (about 40 minutes on the machine it was made on). `--enable-opus` builds the voice chat codec (`vaudio_opus.dll`).

Optional, the `sb_extras` module (audio from bytes, loudness, Windows speech, one-shot gestures, microphone recording). The game is built and runs without it; it is built only when named, with the same configuration as the sandbox:

```bash
export WAFLOCK=.lock-waf_hl2sb
python waf build --targets=sb_extras
unset WAFLOCK
```

Copy `build-hl2sb\sb_extras\sb_extras.dll` to `hl2sb\bin` (of the server, and of every player who should hear its sounds). To remove it, delete that file. The game looks for it there only, under that name, when it starts.

Optional, a dedicated server (a server without a game window). It uses the sandbox's own `server.dll` from above:

```bash
export WAFLOCK=.lock-waf_dedicated
python waf configure -T release -d --build-games=hl2sb \
  --check-c-compiler=gcc --check-cxx-compiler=g++ \
  -o ../build-dedicated --prefix=../install-dedicated
python waf install
unset WAFLOCK
```

### Linux

Tested on Fedora 42. The packages (other distributions have the same under similar names):

```bash
sudo dnf install gcc gcc-c++ pkgconf-pkg-config \
  'pkgconfig(sdl2)' 'pkgconfig(openal)' 'pkgconfig(libcurl)' 'pkgconfig(opus)' 'pkgconfig(vorbis)' \
  'pkgconfig(libedit)' 'pkgconfig(freetype2)' 'pkgconfig(fontconfig)' 'pkgconfig(zlib)' \
  'pkgconfig(bzip2)' 'pkgconfig(libpng)' 'pkgconfig(libjpeg)' espeak-ng
```

`libedit` is for the dedicated server. `espeak-ng` is only needed to run: it speaks where Windows has its own voices. Without it `sbtts.Speak` is refused. If Anaconda is installed, leave it out of `PATH` while building, or its libraries are mixed in.

```bash
# the engine and Half-Life 2: Deathmatch
python3 waf configure -T release --disable-warns --build-games=hl2mp --enable-opus \
  -o ../build-linux-hl2mp --prefix=../install-linux-hl2mp
python3 waf install

# the sandbox's client and server, and the optional sb_extras module
export WAFLOCK=.lock-waf_hl2sb
python3 waf configure -T release --disable-warns --build-games=hl2sb \
  -o ../build-linux-hl2sb --prefix=../install-linux-hl2sb
python3 waf build --targets=client,server,sb_extras

# optional, the dedicated server
export WAFLOCK=.lock-waf_dedicated
python3 waf configure -T release -d --disable-warns --build-games=hl2sb \
  -o ../build-linux-dedicated --prefix=../install-linux-dedicated
python3 waf install
unset WAFLOCK
```

The game folder is set up as described below, with these differences:

- Delete `client.so` and `server.so` from Steam's `hl2mp/bin`.
- `hl2sb/bin` gets `libclient.so` and `libserver.so` from `build-linux-hl2sb/game`, and `libsb_extras.so` from `build-linux-hl2sb/sb_extras`, renamed to `sb_extras.so`.
- The scripts are installed with `python3 scripts/hl2sb/install_content.py <game folder>`. It also links a `gmod9` pack (`--remove-links` takes the links away), and copies `play_sandbox.sh` and `dedicated_server.sh` into the game folder: start those.
- The tests are `test_lua.py` and `test_mp.py` in `scripts/hl2sb`, both with the game folder as argument.
- On Wayland the game has to run through XWayland (`SDL_VIDEODRIVER=x11`, which `play_sandbox.sh` sets).

## Setting up the game folder

Use a new folder, so that your Steam installation stays untouched. The scripts expect `Documents\hl2mp-mingw`; pass `-GameDir <folder>` to use another.

1. Copy `hl2`, `hl2mp` and `platform` from Steam's `Half-Life 2 Deathmatch` folder.
2. Copy the contents of `install-hl2mp` over it: `hl2_launcher.exe`, `bin` and `hl2mp\bin`. Do not copy Steam's own `bin` folder. The `.dll.a` files are not needed.
3. Copy the `content` folder of hl2sb-src-ai into it and rename it to `hl2sb`. Delete the DLLs in `hl2sb\bin`.
4. Copy `client.dll` and `server.dll` from `build-hl2sb\game\client` and `build-hl2sb\game\server` to `hl2sb\bin`.
5. For the dedicated server, copy `dedicated_launcher.exe` and the `bin_dedicated` folder from `install-dedicated`.
6. Install this repository's sandbox scripts:

   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\hl2sb\install_content.ps1
   ```

   If there is a `gmod9` folder, this also installs its tool models and sounds, and links its props into `hl2sb\mounted`. Nothing in `gmod9` is changed. Run it again if you add `gmod9` later.

   > **Careful:** `hl2sb\mounted` holds links to the real `gmod9` files. Remove them with `scripts\hl2sb\install_gmod9_content.ps1 -Remove` before deleting the `hl2sb` folder: some programs follow links and would delete the originals.

The result:

```
hl2mp-mingw\
  hl2_launcher.exe
  bin\          engine DLLs from this repository
  bin_dedicated\  optional, the dedicated server's engine DLLs
  platform\     from Steam
  hl2\          from Steam
  hl2mp\        from Steam, with bin\ from this repository
  hl2sb\        HL2: Sandbox content, with bin\ and Lua from this repository
  gmod9\        optional
```

## Playing

```bat
hl2_launcher.exe -game hl2sb -windowed -w 1024 -h 768 -console
```

Then type `map sb_field` in the console. Use `-game hl2mp` for plain Deathmatch.

- Close the welcome message with **OK**, then hold **Q** for the spawn menu.
- With the tool gun, choose a tool in the **Tools** tab, then use left click, right click and reload.
- Look at a surface near you before you spawn something; it appears where you aim.
- Limits per player are console variables, for example `sbox_maxprops` (500) and `sbox_maxragdolls` (32).
- The **NPCs** tab picks the weapon of the NPCs spawned next (Combine soldiers take no stunstick or crowbar, metrocops, Alyx and Barney no crowbar; creatures ignore the choice), and switches **NPC AI** off and on (host only; `sb_ai_disabled`, default 0, kept until the game is closed).
- NPCs and players can hurt and kill friendly NPCs such as citizens, Alyx and Barney. `sb_friendlyfire 0` (default 1) makes them immune to their friends again, as in Half-Life 2.
- Useful commands: `undo`, `hl2sb_save <name>`, `hl2sb_load <name>`.

If Q does nothing, type `bind q +buildmenu` in the console.

### Playing with friends

1. The host starts the game and types `map sb_field` in the console. Up to 8 players can be in; type `maxplayers <number>` before `map` to change that.
2. Friends on the same network type `connect <the host's IP address>` in the console. `ipconfig` shows the address on the host's PC.

- Everyone needs the same build and the same files in `hl2sb` (Lua, gamemodes, addons, maps), and the same optional `gmod9` content. Nothing is downloaded from the host.
- Change the map with `changelevel <map>`. `map <map>` disconnects the others.
- The game uses UDP port 27015. The host's firewall must let it in, and over the internet the router must forward it, or everyone can use a virtual LAN. Set `sv_password` if others could reach it.
- Friends can move and change each other's things. Undo only takes back your own. **Clean up all** and **Remove everything** are for the host.
- The server list has not been checked, so join by address.
- Hold **K** to talk. Everyone in the game hears it.
- To join from a second copy on the same PC, start it with `-multirun` and use the PC's network address. `127.0.0.1` only works after `net_usesocketsforloopback 1` in both.

### Dedicated server

`dedicated_server.cmd` in the game folder starts a server without a game window, on `sb_field` for 8 players. Players join it like any other game. Commands are typed in its window: `changelevel <map>`, `status`, `kick <name>`, `hl2sb_removeeverything`, `quit`. Add options after the file name, for example `dedicated_server.cmd +map sb_wasteland +sv_password secret`. Nobody is the host there, so **Clean up all** and **Remove everything** in the menu are off for players.

## Modding

[LUA-LLM-GUIDE-SANDBOX.md](LUA-LLM-GUIDE-SANDBOX.md) lists the Lua functions, hooks and libraries, with examples. It is written so that an AI assistant can use it too.

| Path | What it is |
|---|---|
| `scripts/hl2sb/content/` | The sandbox gamemode in Lua. Edit it here, then run `install_content.ps1`. |
| `scripts/hl2sb/content/gamemodes/sandbox/gamemode/spawnlists.lua` | What the spawn menu offers. `spawnlists_gmod.lua` beside it has Garry's Mod's prop lists. |
| `scripts/hl2sb/content/gamemodes/sandbox/gamemode/toolgun/` | One file for each tool |
| `scripts/hl2sb/examples/` | An example weapon and an example entity |
| `hl2sb\addons\<name>\lua\` (game folder) | Addons |

`scripts\hl2sb\test_lua.cmd -Quiet` runs the Lua tests in the real game. Close the game first; it takes about two minutes. `scripts\hl2sb\test_mp.ps1` hosts a game, joins it with a second copy and checks what the second player can do.

## Credits

- Valve: the Source Engine, Half-Life 2 and its assets
- [Source Engine: Community Edition](https://github.com/SourceEngine-CommunityEdition/source): the code this fork is based on
- Team Sandbox, Planimeter and contributors: Half-Life 2: Sandbox
- Adnan Zafar: ARGG, the rotation code of the physics gun
- Facepunch and Garry Newman: Garry's Mod, whose public Lua code and prop lists the tools and menu draw on
- PUC-Rio: Lua

## Legal notice

The upstream project describes its code as based on a leaked version of the Source Engine. Valve owns the engine and its related intellectual property. Upstream provides it for education and research only, forbids commercial use, and commits to following removal requests from Valve; the same applies here. Everything is provided as is, without warranty.
