# What the sandbox can take from Garry's Mod

Research only. Nothing was built, run or changed. This file is the one new file, and it is not committed.

## Plain summary

- The build menu is empty because it was never written. The original mod's `buildmenu.lua` is the same empty panel. It is also not bound to any key (`+buildmenu` appears only in the Lua that creates it and in tests).
- Garry's Mod is a good guide for how things should behave. It is not something to copy: its repo states no licence.
- Most of the server side (spawning props and NPCs, weld, rope, hinges, no-collide, undo) can be written in Lua now. The engine already has the constraint entities.
- A menu click cannot reach the server today. Client scripts are deliberately unable to run commands. One small C++ function fixes that without opening up the console.
- The tool gun also needs one small C++ addition: traces do not tell Lua which way the hit surface faces.
- Garry's Mod addons and tools will not run here unchanged, and a compatibility layer is not worth it now.

## Build order

| Phase | What you can do in game afterwards | New C++ |
|---|---|---|
| G1 Menu, props, NPCs | Open the menu, click a prop or NPC to spawn it where you look, undo it | 1 function |
| G2 Tool gun, weld, axis | Weld, hinge, no-collide and remove with a tool gun | 1 trace field |
| G3 More tools, limits | Ballsocket, rope, elastic, colour, freeze; ghost preview; clean up everything | none expected |
| G4 Powered things | Thruster, dynamite, balloon, hoverball, wheel, button | 1 or 2 small ones |
| G5 Saving (optional) | Save and load what you built, copy a contraption | none expected |
| G6 Citizens default | Unchanged from the earlier decision: in Lua, last | none expected |

Tags below: **[V]** read in the code, **[I]** inferred, not tested. Nothing in this document was run.

Paths: port = `C:\Users\Lenovo\Documents\source`; content = `C:\Users\Lenovo\Documents\hl2mp-mingw\hl2sb`; `gmod:` = the `garrysmod/` folder of <https://github.com/Facepunch/garrysmod>, commit `48bccb3` (2026-12-16), shallow clone in `C:\Users\Lenovo\AppData\Local\Temp\claude\s\301648460196\scratchpad\gmod-ref` (may be wiped).

---

## 0. Licence

**Garry's Mod repo** **[V]**: no LICENSE or COPYING file, and the README and CONTRIBUTING state no terms. The nearest statement is in `README.md`: "This repo consists of all Lua, text, and config extensions for Garry's Mod. Binary sources are not public, but are derived from the Source SDK". I found no licence header in its Lua files (some bundled third-party and Valve files carry their own notices).

So this plan assumes **our own code, borrowing ideas and behaviour only**. Copying any of these would need permission from Facepunch: Lua files or parts of them, `settings/spawnlist_default/*.txt`, tool gun or gmod entity models, icons, sounds, language strings.

**Our side** **[V]**:
- `hl2sb-src-ai\LICENSE`: "The MIT License (MIT) Copyright (c) 2015 Planimeter". Lua file headers say "Copyleft 2010, Team Sandbox, Some rights reserved".
- Port `README.md`: based on leaked Source code, "for **educational and research purposes only**", "**No Commercial Use**". There is no LICENSE file at the port's root.
- The untracked `valvemail license screenshot.jpg` is about Source engine code. I cannot tell whether it is genuine, and it says nothing about Garry's Mod.

## 1. Spawn menu

**How Garry's Mod does it** **[V]**
- Two halves: spawnable things on the left, tool list and tool settings on the right (`gmod:gamemodes/sandbox/gamemode/spawnmenu/spawnmenu.lua:17-35`).
- Left tabs are registered one by one (spawnlists, weapons, entities, NPCs, vehicles, saves, dupes) with `spawnmenu.AddCreationTab` (`.../creationmenu/content/contenttypes/*.lua`).
- Content is data: model lists in `settings/spawnlist_default/`, NPCs as a registered list with class, category, weapons, keyvalues (`gmod:lua/autorun/base_npcs.lua`).
- A click runs a console command: `gm_spawn`, `gm_spawnsent`, `gmod_spawnnpc`, `gm_spawnswep`, `gm_spawnvehicle` (`contenticon.lua:292,340`; `commands.lua:121,662,898`).
- The server checks: player alive, path shape and model validity, NPC must be in the list, gamemode hooks, limits (`commands.lua:56-105, 412-419, 612-625`; `player_extension.lua:11`). Then it traces from the eyes, creates the entity, pushes it out of walls, and registers undo and cleanup.

**What suits us**
- Take: categories as tables, click to request, server-side validation, spawn at the eye trace, undo and cleanup registration.
- Skip: spawn icons (we have no model panel), search, content browsing, player-editable spawnlists.

**Widgets we have** **[V]**: `Panel`, `EditablePanel`, `Frame`, `Button`, `CheckButton`, `PropertyDialog`, `PropertyPage`; `surface` drawing and text; `input` cursor and keys (`public/vgui_controls/lPanel.cpp:444`, `game/client/scripted_controls/`, `public/vgui/LISurface.cpp:129`, `public/vgui/LIInput.cpp`). Missing: list or scroll view, label, text entry, slider, image or model panel.

**So** **[I]**: a `Frame`, a row of category buttons, a grid of text buttons with page buttons (or `OnMouseWheeled`), and a tool column with +/- buttons for numbers. Buttons use `SetCommand`; the parent panel's `OnCommand` hook receives the click (`lPanel.cpp:331`).

**Opening it**: handle a key in the client `KeyInput` hook (`game/client/clientmode_shared.cpp:755`) so no config file has to change.

## 2. Client to server requests

**What client Lua can send today: nothing** **[V]**
- Client `engine` library has no `ClientCmd` or `ServerCmd`; left out on purpose (`public/lcdll_int.cpp:206`).
- `concommand.Create` only registers a command in the script's own DLL (`public/tier1/lconvar.cpp:154-218`). The server can register commands that you type in the console; client scripts cannot run them.
- Client ConVars are stripped of the userinfo flag, so the server cannot read them either (`lconvar.cpp:373`).
- No net or usermessage binding in Lua.

**Smallest addition** **[I]**
- One client-only C++ function in `public/lcdll_int.cpp`, for example `engine.RequestSandbox(action, id, ...)`.
- C++ builds the string itself: the fixed command name `hl2sb_menu` plus the arguments, each limited to `[A-Za-z0-9_.-]`, total length capped. It sends it with `engine->ServerCmd`. No `;`, quotes, newlines or slashes, so no second command can be smuggled in.
- The server side is pure Lua: `concommand.Create("hl2sb_menu", handler, ...)`.
- A server-supplied script could call it, but only to make menu requests to that same server.

**Server must check** (menu input is untrusted):
- The player exists (the console can run the command with no player) and is alive.
- `id` is a key in a server-side table. The client never sends a class name or model path.
- A short per-player delay between requests, and per-type limits.
- Spawn point: trace from the player's eyes with a maximum distance; refuse if no hit or the start is solid.
- Numeric settings clamped to a range.
- For tools: the target is not a player or the world (where that matters), has a physics object, and is within range.

## 3. Tool gun

**Garry's Mod** **[V]** (`gmod:gamemodes/sandbox/entities/weapons/gmod_tool/`)
- One weapon. Each file in `stools/` defines a `TOOL` table that is loaded into the weapon (`shared.lua`, loop at the end).
- Shared code runs on both sides: the weapon traces, calls `LeftClick`/`RightClick`/`Reload` on the current tool, then plays the effect. The client returns early; the server does the work.
- Tool state is a list of picked objects plus a stage and operation number sent to the client (`object.lua:112`).
- Settings are client ConVars sent to the server as userinfo (`stool.lua:33,67`).
- Ghost preview is a spare prop, server-side in singleplayer (`ghostentity.lua:6`). Help text and a screen on the viewmodel show the stage.

**Ours**

| Need | State |
|---|---|
| Scripted weapon, attack/reload/deploy/holster hooks, client prediction | Have **[V]** (`content\lua\weapons\weapon_example`, `weapon_hl2mpbase_scriptedweapon.cpp`) |
| Line and hull trace with hit entity, position, physics bone | Have **[V]** (`lutil_shared.cpp`, `lgametrace.cpp:106`) |
| Surface normal from a trace | **Missing** **[V]**: `lgametrace.cpp:106-137` exposes no `plane`. Add a `normal` field (small) |
| Tool state on the server | Plain Lua tables |
| Stage shown on the client | No networked Lua vars. Use the weapon's `m_iClip2` as the stage number **[I]** |
| Settings | Client keeps them and sends them with the request function from section 2 |
| HUD text | Have **[V]**: `HudViewportPaint` hook (`scriptedhudviewport.cpp:33`) plus `surface` text |
| Ghost preview | Server-side `prop_dynamic` with alpha, moved in `GM:Think` **[I]**; fine for a listen server |
| Weapon think | The scripted weapon has no `Think` call **[V]**; use `GM:Think` |

Two traps:
- A weapon with no ammo never gets `PrimaryAttack` unless it is a melee weapon (`basecombatweapon_shared.cpp:1731`). Give it `clip_size = 1` and never spend it **[I]**.
- HL2 has no tool gun model; use the pistol or 357 model.

Keep it simple: one `weapon_toolgun` and a `toolgun/<name>.lua` folder of small tables with `left`, `right`, `reload`, `help`.

## 4. Tools

**Engine support** **[V]**: `phys_constraint`, `phys_hinge`, `phys_ballsocket`, `phys_lengthconstraint`, `phys_slideconstraint`, `phys_pulleyconstraint`, `phys_ragdollconstraint`, `phys_spring`, `phys_thruster`, `phys_torque`, `phys_motor`, `phys_keepupright`, `logic_collision_pair`, `keyframe_rope` and `move_rope` are all in this tree (`game/server/physconstraint.cpp`, `phys_controller.cpp`, `physobj.cpp`, `rope.cpp`, `logicentities.cpp:2441`).

**Lua route with no new C++** **[I]**, built from bindings that exist **[V]**: `CreateEntityByName` (`lbaseentity_shared.cpp:1423`), `KeyValue` (`:716`), `SetName` (`lbaseentity.cpp:89`), `SetAbsOrigin`, `Spawn`, `Activate`, `AcceptInput` (`lbaseentity.cpp:144`), `Remove`.

Constraint entities find their targets by name (`physconstraint.cpp:391-392`). Lua gives each picked prop a unique name (keeping an existing one) and passes it as `attach1`/`attach2`. An empty name means the world. This replaces Garry's Mod's `SetPhysConstraintObjects`. Limit: it attaches a ragdoll's root object only, not the limb you clicked.

| Tool | What it does | Engine feature | In our Lua now? | Missing C++ | Effort |
|---|---|---|---|---|---|
| NPC spawner (menu) | Spawn an NPC with a weapon | entity create, `additionalequipment` | Yes **[V]** (also `SetAllowPrecache`) | none; maybe a `DispatchSpawn` binding if plain `Spawn` misbehaves **[I]** | small |
| Remover | Delete prop and its constraints | `Remove` | Yes **[V]** | none | small |
| Weld | Rigidly join two objects | `phys_constraint` | Yes | none for join-in-place; `trace.normal` for snap-and-rotate like gmod | small |
| Axis | Hinge | `phys_hinge` (`hingeaxis`, `hingefriction`) | Yes | `trace.normal` | small |
| Ballsocket | Free rotation joint | `phys_ballsocket` | Yes | none | small |
| No-collide | Two objects pass through each other | `logic_collision_pair` | Yes | none | small |
| Rope | Length limit with visible rope | `phys_lengthconstraint` (`attachpoint`, `addlength`), `keyframe_rope` | Create yes; attaching the rope ends to a point on a prop needs testing | none expected **[I]** | medium |
| Elastic | Spring | `phys_spring` (`springaxis`, `constant`, `damping`) | Yes | none | medium |
| Freeze, gravity, mass | Change physics properties | physics object | Yes **[V]**: `EnableMotion`, `EnableGravity`, `SetMass` | none | small |
| Colour | Tint and transparency | render colour | Yes **[V]**: `SetRenderColor`, `rendermode` keyvalue | none | small |
| Material | Replace a prop's material | per-entity material override | **No** | new networked field plus `SetMaterial`; header change | large, leave out |
| Thruster | Push while a key is held | `phys_thruster` (`attach1`, `force`; inputs Activate/Deactivate) | Yes | `trace.normal` | medium |
| Wheel | Driven wheel | `phys_hinge` plus `phys_torque`/`phys_motor` | Partly: `AcceptInput` passes no value (`lbaseentity.cpp:144`), so speed cannot be changed | value argument for `AcceptInput` | medium to large |
| Button | Press E to trigger things | scripted entity with Use | **No**: scripted entities have no `Use` hook **[V]** (`basescripted.cpp`) | `ENT:Use` hook | medium |
| Balloon | Floats, roped to a prop | gravity off and force, rope | Yes (`ApplyForceCenter`) | none; needs a stand-in model | medium |
| Hoverball | Holds a height | scripted entity `Think`, `SetVelocity` | Yes | none | medium |
| Dynamite | Explodes on key | `env_explosion` | Yes **[I]** | none | small |
| Light, trails | Attach a light or trail | `light_dynamic`, `env_spritetrail` | Yes **[I]** | none | small |
| Duplicator | Copy a contraption | own records of entities and constraints | Partly: position, angles, model, class readable | none for our own props; ragdoll poses would need physics-object bindings | large |
| Winch, hydraulic, muscle, pulley, motor, slider | Changing-length or driven joints | slide/pulley constraints, runtime changes | Create only | several | leave out |

## 5. Supporting systems

| System | Worth it in single-player or listen server? | How |
|---|---|---|
| Undo | **Yes, from the first phase** | Per-player stack of entity lists in Lua; server command `undo` |
| Cleanup | Yes | Per-player and everyone; remove by the same lists; `ClientDisconnected` hook exists |
| Limits | Yes, light | A few `sbox_max*` ConVars (props, NPCs, constraints); high by default. Mainly protects against edict exhaustion |
| Constraint registry | Yes | Lua table of what joins what; needed by remover, reload and duplicator. Sweep entries whose entities are gone |
| Prop protection | No for now | Store the owner on spawn so it can be added later |
| Saving | Later, optional | Own Lua text file of spawned things; server Lua can write files |
| Duplicator | Later, optional | Builds on the registry and saving |

## 6. Compatibility with Garry's Mod addons and tools

**Not realistic without a large layer.** Writing our own small tools is much cheaper.

Obstacles:
- **Syntax** **[V]**: stock Lua 5.1 cannot parse `continue`, `!=`, `&&`, `||`, `!`, or `//` comments. In the tool gun folder alone: `!=` in 26 files, `!` in 40, `&&`/`||` in 36, `continue` in 6 (rough pattern counts). This needs a source translator or a modified Lua.
- **API names** **[V]**: almost everything differs (`ents.Create` vs `CreateEntityByName`, `util.TraceLine{...}` vs `UTIL.TraceLine(...)`, `Player:GetShootPos` vs `Weapon_ShootPosition`, `SWEP.ViewModel` vs `SWEP.viewmodel`).
- **Libraries we lack** **[V]**: `net`, `derma`/`vgui.Create` classes, `list`, `numpad`, `constraint`, `duplicator`, `undo`, `cleanup`, `timer`, `language`, `file`, `draw`, `render`.
- **Engine functions** **[I]**: many are Facepunch C++ with no equivalent (`SetPhysConstraintObjects`, networked vars, motion controllers, per-bone physics).
- **Content**: addons expect gmod models, materials and often other games.
- **Security**: any layer must stay inside the client sandbox, which removes things gmod scripts assume.

A very simple server-only addon could be ported by hand. A tool file cannot be dropped in and run.

## Phases in detail

Gamemode Lua goes under `content\gamemodes\sandbox\`; weapons and entities under its `content\lua\` folder, which the gamemode loader reads (`luamanager.cpp:969-974`) **[V]**, so hl2mp is unaffected. Client files must stay `.lua` under `lua\`, `gamemodes\` or `addons\<name>\lua\` because of the sandbox. New C++ is in `.cpp` files only, apart from the optional G4 hook.

Each phase: one run of `scripts\hl2sb\test_lua.cmd`, one hl2mp compile check if C++ changed, and the few checks listed.

### G1. Filled menu, prop and NPC spawning, undo
- **Files** (under `gamemodes\sandbox\gamemode\`): rewrite `scripted_controls\buildmenu.lua`; new `spawnlists.lua` (shared table of id, name, model or class, weapon); new `spawn.lua` (server: handler, validation, spawning); new `undo.lua` (server).
- **C++**: `engine.RequestSandbox` in `public/lcdll_int.cpp`.
- **In game**: hold the menu key, click a prop or NPC, it appears where you look; undo removes it.
- **Lists**: write our own, using HL2 and HL2:DM models. Include ragdolls (`prop_ragdoll`). NPCs: citizen, combine soldier, metropolice, zombies, headcrabs, antlion, vortigaunt, Alyx, Barney. Leave out breen, eli and monk until their animations are fixed (earlier plan, section E3).
- **Checks**: a prop and a `npc_citizen` spawn and are visible; an unknown id is refused; argument with `;` is rejected; NPCs animate and move on a map with nodes.

### G2. Tool gun: weld, axis, no-collide, remover
- **Files**: `content\lua\weapons\weapon_toolgun\{shared,init,cl_init}.lua`; `gamemode\toolgun\{weld,axis,nocollide,remover}.lua`; `gamemode\constraints.lua`; `gamemode\cl_toolhud.lua`; tool column in the menu; give the weapon in `init.lua`.
- **C++**: `trace.normal` in `public/lgametrace.cpp`.
- **In game**: pick a tool in the menu, click two props to weld or hinge them, reload to detach, undo works on constraints.
- **Checks**: welded props move as one; a hinge turns about the clicked face; removing a welded prop leaves no error.

### G3. More tools, ghost preview, cleanup and limits
- **Files**: `toolgun\{ballsocket,rope,elastic,colour,physprop}.lua`; `gamemode\ghost.lua`; `gamemode\cleanup.lua`.
- **C++**: none expected.
- **In game**: rope and spring things together, recolour and freeze props, see where a welded prop will land, clear your spawns.
- **Checks**: rope is visible and follows the prop; cleanup removes props, NPCs and constraints; a limit stops the next spawn.

### G4. Powered things
- **Files**: `content\lua\entities\sb_thruster|sb_dynamite|sb_balloon|sb_hoverball|sb_wheel|sb_button\`; matching `toolgun\*.lua`.
- **C++**: value argument for `AcceptInput` (`game/server/lbaseentity.cpp`) for wheels; `ENT:Use` hook (`game/shared/basescripted.cpp`, possibly `.h`) for buttons.
- **In game**: thrusters and wheels driven by bound keys, dynamite, balloons.
- **Keys**: register server commands such as `+sb_thrust` that players bind.
- **Checks**: thruster pushes only while the key is held; dynamite damages nearby props.

### G5. Saving and duplicator (optional)
- **Files**: `gamemode\save.lua`, `toolgun\duplicator.lua`.
- **C++**: none expected.
- **In game**: save, reload the map, load; copy a welded contraption.
- **Checks**: a saved two-prop weld comes back welded.

### G6. Citizens default
As already decided: in Lua, after everything else.

## Decisions made (2026-12-29), these override the text above and below

- **Scope**: G1 to G5 are all built, by one agent. G6 (citizens) stays last.
- **Licence**: the user says Garry has stated that this repo is not the binary source code and may be copied freely for your own offshoots, as long as it is not monetized, and this project is not. So copying and adapting from the repo is allowed. Not independently verified; the repo itself states no terms. Adapted files get a header naming the source.
- **Client request function** (`engine.RequestSandbox`): approved by the user.
- **Menu key**: hold Q, done as a plain rebind of `q` to `+buildmenu`.
- **Wheels and buttons**: included, with the C++ they need.
- **Version control**: the user had no preference. Chosen by Claude: new gamemode Lua lives in `scripts/hl2sb/content/` in this repo and is copied to the game folder.

## Open decisions (as first written; answered above)

1. **Licence**: keep to our own code (assumed), or ask Facepunch for permission to copy anything.
2. **Approve `engine.RequestSandbox`** (or another name). Without it the menu cannot spawn anything, and only typed or bound console commands work.
3. **Menu key**: hold Q like Garry's Mod (takes over "last weapon"), or another key.
4. **Where the new Lua is version-controlled**: the content folder is not a git repository; the port tracks only examples and tests under `scripts/hl2sb/`. Suggest a `scripts/hl2sb/content/` folder copied to the game folder.
5. **G4 scope**: wheels and buttons are the two that cost C++; they can be dropped.

## Something noticed along the way

Client scripts can call `Panel:FindSiblingByName` on the Lua root panel and may reach C++ panels of the client DLL, then call `OnCommand` on their children (`public/vgui_controls/lPanel.cpp:405,453`; `clientmode_shared.cpp` parents the root beside the viewport) **[I]**. The HL2:DM panels I looked at run only fixed commands, but `CCommentaryModelViewer` passes the string to `ClientCmd` if it exists. `FindSiblingByName` also does not check for a null panel (`vgui2/vgui_controls/Panel.cpp:1637`), which could crash. Not tested; worth a short look, separate from this plan.

## Not verified

- Nothing was run: none of the Lua constraint recipes, spawning, or widget layouts.
- Whether `Spawn`/`Activate` from Lua is enough for every NPC and `prop_physics`, or `DispatchSpawn` is needed.
- Which models exist in the installed VPKs (balloon, button, thruster stand-ins).
- Whether `engine->ServerCmd` to a Lua-registered server command behaves as expected on a listen server.
- The C++ panel reach described above.
- Garry's Mod's binary side is not public; its engine functions are judged from how its Lua calls them.
