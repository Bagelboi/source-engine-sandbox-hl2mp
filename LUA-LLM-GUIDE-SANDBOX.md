# Lua guide for Half-Life 2: Sandbox (hl2sb), written for language models

Read this before writing Lua for this game. It is **Lua 5.1** inside a Source engine
Half-Life 2: Deathmatch build. It looks like Garry's Mod but **the API is different**: do not
use a function you remember from Garry's Mod unless it is listed here. The lists in part 12
come from the C++ sources, so a name that is missing there does not exist.

Placeholders in `<angle brackets>` are yours to replace. Paths are relative to the mod folder
`hl2sb` in the game folder unless they begin with `scripts/` or `game/` (this repository).

## 1. Rules that prevent most mistakes

1. Not Garry's Mod. Common wrong guesses:

   | Garry's Mod | Here |
   |---|---|
   | `hook.Add`, `hook.Remove`, `hook.Run` | `hook.add`, `hook.remove`, `hook.call(event, gamemode, ...)` |
   | `CurTime()`, `FrameTime()` | `gpGlobals.curtime()`, `gpGlobals.frametime()` (functions) |
   | `SERVER`, `CLIENT` | `_GAME`, `_CLIENT` (true or nil) |
   | `ents.Create(class)` | `CreateEntityByName(class)` (server) |
   | `ent:SetPos`, `ent:GetPos` | `ent:SetAbsOrigin(vec)`, `ent:GetAbsOrigin()` |
   | `ent:SetAngles`, `ent:GetAngles` | `ent:SetAbsAngles(ang)`, `ent:GetAbsAngles()` |
   | `ent:Spawn()` | `ent:DispatchSpawn()` then `ent:Activate()` |
   | `ent:Remove()` | `UTIL.Remove(ent)` |
   | `ent:EntIndex()`, `ent:GetClass()` | `ent:entindex()`, `ent:GetClassname()` |
   | `ent:GetPhysicsObject()` | `ent:VPhysicsGetObject()` |
   | `ply:Give(class)` | `ply:GiveNamedItem(class)` |
   | `LocalPlayer()` | `_R.CBasePlayer.GetLocalPlayer()` (client) |
   | `Entity(1)`, `player.GetByID` | `UTIL.PlayerByIndex(1)` |
   | `util.TraceLine{...}` | `UTIL.TraceLine(start, endpos, mask, ignore, group, tr)` fills `tr` |
   | `tr.Entity`, `tr.HitPos`, `tr.HitNormal` | `tr.m_pEnt`, `tr.endpos`, `tr.normal` |
   | `math.random` for shared code | `random.RandomFloat`, `random.RandomInt`, `UTIL.SharedRandom*` |
   | `net`, `timer`, `file`, `umsg`, `AddCSLuaFile`, `NWVars` | do not exist, see part 10 |
   | `RunConsoleCommand` (client) | does not exist: call Lua functions directly |

2. Server and client are separate Lua states and share no variables, even in a local game.
3. The client state can only *read* entities (faces are the one exception, see "Faces and lip sync").
   Change the world on the server.
4. Test every stored entity with `IsValid(ent)` before use. Indexing a removed one is an error.
5. A hook that raises an error is **removed** until the next map. A gamemode function that
   raises one is set to nil. If something "worked once", look for an error in the log.
6. In a hook, return nothing unless you want to decide the outcome. The first hook that returns
   a non-nil value stops the other hooks **and the gamemode function** of that event.
7. Everything is reloaded at each map start. There is no hot reload: reload the map.
8. Use `.` for library functions (`UTIL.Remove(e)`) and `:` for methods (`e:GetHealth()`).
9. `Vector` and `QAngle` are values with `x y z`. Two of a kind can be added and
   subtracted; `*` and `/` take a number, for `QAngle` always on the right (`a * 2`).
10. Standard Lua 5.1: `~=`, `and/or/not`; no `!=`, `&&`, `continue`, `//` or `goto`.

## 2. The Lua states

| State | True global | Can do |
|---|---|---|
| Server | `_GAME` | everything on the server: entities, physics, files, console |
| Client | `_CLIENT` | draw, input, menus, read entities, predict the player's own weapon |
| Main menu | `_GAMEUI` (and `_CLIENT`) | menus; loads `lua/gameui/` |

The client state is a sandbox, because a server can supply its scripts: no `os`, `io`, `loadlib`
or native modules, a reduced `debug`, no `filesystem`, and it only loads `.lua` files below
`lua/`, `gamemodes/` and `addons/<name>/lua/`.

On the client, entity classes keep only methods that begin with `Get`, `Is`, `Has`, `Eye`,
`World` or `Local`, and a few more. While `PrimaryAttack` and the like run for the local
player's own weapon these also work: `WeaponSound`, `SendWeaponAnim`, `DefaultReload`
(weapon); `DoMuzzleFlash`, `SetAnimation`, `FireBullets`, `ViewPunch`, `DoAnimationEvent`,
`SetSuitUpdate` (owner).

Useful globals: `_R` (metatables by class name, for example `_R.CBaseEntity`), `_E` (enums, for
example `_E.MASK.SOLID`), `NULL`, `_GAMEMODE` (the running
gamemode), `bit` (`bit.band`, `bit.bor`, `bit.lshift`, ...).

## 3. Files and load order

```text
lua/includes/extensions/*.lua     both   library extensions
lua/includes/modules/*.lua        both   hook, concommand, cvar, entity, gamemode, weapon, save
lua/game/shared/*.lua             both   put small scripts here ...
lua/game/server/*.lua             server
lua/game/client/*.lua             client
lua/weapons/<class>/              init.lua on the server, cl_init.lua on the client
lua/entities/<class>/             the same
gamemodes/<name>/gamemode/        init.lua / cl_init.lua
gamemodes/<name>/content/lua/weapons|entities/<class>/
addons/<addon>/                   a folder laid out like the mod folder, mounted at start
```

They load in this order at every map start: extensions, modules, `game/shared`, `game/client`
or `game/server`, weapons, entities, the base gamemode `deathmatch`, then the gamemode that the
console variable `gamemode` names (default `sandbox`) with its own content. Then the
`Initialize` hook runs. So scripts in `lua/game/` run before `_GAMEMODE` and `SB` exist: use
them inside hooks or later, not at file level.

`include("file.lua")` is relative to the current file. The usual pattern is a `shared.lua` that
both `init.lua` and `cl_init.lua` include.

**To add something, make an addon** (`addons/<addon>/lua/...`) and leave the shipped files alone.
In this repository, shipped mod files live in `scripts/hl2sb/content/`.

## 4. Hooks

```lua
require( "hook" )
hook.add( "PlayerSpawn", "myaddon_health", function( ply )   -- server
  ply:SetHealth( 150 )
end )
hook.remove( "PlayerSpawn", "myaddon_health" )   -- an error if no hook was ever added to that event
```

The name is unique per event: adding the same name again replaces the hook. The order of hooks
of one event is undefined.

On a dedicated server there is no local player: do not take player 1 for the host (`SB.IsHost` in the
sandbox, `engine.IsDedicatedServer()` elsewhere). A console command typed there has no valid `ply`.

In a gamemode the same event is a method: `function GM:PlayerSpawn( ply ) ... end`.

Meaning of the last column:

- `-`: the engine ignores the result.
- a type (`bool`, `number`, ...): a result of that type replaces the engine's own answer; nil
  or another type leaves it.
- `` `false` blocks the default ``: return `false` to skip what the engine would do.

| Name | Where | Arguments | Return value used |
|---|---|---|---|
| `ActivateClientUI` | client | - | - |
| `AddLevelDesignerPlacedObject` | server | entity: Entity | `false` blocks the default |
| `AllowDamage` | server | victim: Entity, info: CTakeDamageInfo | bool |
| `CalcPlayerView` | both | player: Player, eyeOrigin: Vector, eyeAngles: QAngle, fov: number | Vector, QAngle, number: new eye position, angles, fov (nil keeps one) |
| `CanEnterVehicle` | server | player: Player, vehicle: Entity, role: int | bool |
| `CanHavePlayerItem` | server | player: Player, item: Weapon | bool |
| `CanPlayerHearPlayer` | server | listener: Player, talker: Player, proximity: bool | bool, bool |
| `CanShowSpeakerLabels` | client | - | bool |
| `CheatImpulseCommands` | server | player: Player, impulse: int | `false` blocks the default |
| `CheckChatForReadySignal` | server | player: Player, chatmsg: string | - |
| `CheckGameOver` | both | - | bool |
| `CleanUpMap` | server | - | - |
| `ClientConnected` | server | player: Player, name: string, address: string, reject: string, maxrejectlen: int | bool |
| `ClientDisconnected` | server | player: Player | - |
| `ClientSettingsChanged` | both | player: Player | - |
| `CreateStandardEntities` | both | - | - |
| `DeathNotice` | both | victim: Player, info: CTakeDamageInfo | - |
| `DrawHeadLabels` | both | player: Player | `false` blocks the default |
| `FlItemRespawnTime` | server | item: Entity | number |
| `FlPlayerFallDamage` | server | player: Player | number |
| `FlPlayerSpawnTime` | server | player: Player | number |
| `FlWeaponRespawnTime` | both | weapon: Weapon | number |
| `FlWeaponTryRespawn` | both | weapon: Weapon | number |
| `FPlayerCanRespawn` | server | player: Player | bool |
| `FPlayerCanTakeDamage` | server | player: Player, attacker: Entity, info: CTakeDamageInfo | bool |
| `FShouldSwitchWeapon` | server | player: Player, weapon: Weapon | bool |
| `GetGameDescription` | both | - | string |
| `GetMapRemainingTime` | both | - | number |
| `GetPlayerTextColor` | client | entindex: int, r: int, g: int, b: int | int, int, int: r, g, b |
| `GiveDefaultItems` | server | player: Player | any non-nil value: handled |
| `GoToIntermission` | both | - | - |
| `HideClientUI` | client | - | - |
| `Host_Say` | server | player: Player, text: string, teamonly: bool | `false` drops the message, a string replaces it |
| `HudElementShouldDraw` | client | name: string | bool |
| `HudViewportPaint` | client | - | - |
| `InitHUD` | server | player: Player | - |
| `Initialize` | both | - | - |
| `IsIntermission` | both | - | bool |
| `ItemShouldRespawn` | server | item: Entity | int |
| `KeyInput` | client | down: int, keynum: int, binding: string | int |
| `LevelInit` | server | mapName: string, mapEntities: string, oldLevel: string, landmarkName: string, loadGame: bool, background: bool | - |
| `LevelInitPostEntity` | client | - | - |
| `LevelInitPreEntity` | client | mapName: string | - |
| `LevelShutdown` | both | - | - |
| `NetworkIDValidated` | server | userName: string, networkID: string | - |
| `OnEntityCreated` | both | entity: Entity | - |
| `OnScreenSizeChanged` | client | oldWide: int, oldTall: int | - |
| `PlayerCanHearChat` | server | listener: Player, speaker: Player | bool |
| `PlayerCanPickupObject` | server | object: Entity, massLimit: number, sizeLimit: number | bool |
| `PlayerDeathSound` | server | player: Player, info: CTakeDamageInfo | `false` blocks the default |
| `PlayerDeathThink` | server | player: Player | - |
| `PlayerEntSelectSpawnPoint` | server | player: Player | Entity |
| `PlayerGotItem` | server | player: Entity, item: Entity | - |
| `PlayerInitialSpawn` | server | player: Player | - |
| `PlayerKilled` | both | victim: Player, info: CTakeDamageInfo | - |
| `PlayerPickupObject` | server | player: Player, object: Entity, limitMassAndSize: bool | `false` blocks the default |
| `PlayerRelationship` | both | player: Entity, target: Entity | int |
| `PlayerSpawn` | server | player: Player | `false` blocks the default |
| `PlayerThink` | server | player: Player | - |
| `PlayerTraceAttack` | both | player: Player, info: CTakeDamageInfo, dir: Vector, trace: CGameTrace | `false` blocks the default |
| `PlayerUse` | both | player: Player | - |
| `PostDrawTranslucentRenderables` | client | 0: bool, 0: bool | - |
| `Precache` | both | - | - |
| `RemoveLevelDesignerPlacedObject` | server | entity: Entity | `false` blocks the default |
| `RestartGame` | server | - | - |
| `ServerActivate` | server | edictCount: int, clientMax: int | - |
| `ShouldCollide` | both | collisionGroup0: int, collisionGroup1: int | bool |
| `ShouldDrawDetailObjects` | client | - | bool |
| `ShouldDrawEntity` | client | ent: Entity | bool |
| `ShouldDrawFog` | client | - | bool |
| `ShouldDrawLocalPlayer` | client | player: Player | bool |
| `ShouldDrawParticles` | client | - | bool |
| `ShouldDrawViewModel` | client | - | bool |
| `ShouldHideServer` | server | - | bool |
| `Think` | both | - | - |
| `VecItemRespawnAngles` | server | item: Entity | QAngle |
| `VecItemRespawnSpot` | server | item: Entity | Vector |
| `VecWeaponRespawnSpot` | both | weapon: Weapon | Vector |
| `Weapon_Equip` | server | player: Player, weapon: Weapon | - |
| `WeaponShouldRespawn` | both | weapon: Weapon | int |

Notes:

- `Think` runs every server tick on the server and every frame on the client. Keep it cheap.
- `KeyInput` on the client: return `0` to swallow the key, `1` to let the engine use it.
- Draw on the HUD only inside `HudViewportPaint`.
- There is no hook for damage *amounts*. `AllowDamage` allows or refuses damage and receives
  `info`, and `PlayerTraceAttack` can block a hit.

## 5. Entities (`lua/entities/<class>/`)

`ENT` is the global table to fill. A complete example is in
`scripts/hl2sb/examples/lua/entities/sent_example/shared.lua`.

```lua
-- shared.lua (init.lua and cl_init.lua contain: include( "shared.lua" ))
ENT.__base    = "prop_scripted"     -- parent class, the default
ENT.__factory = "CBaseAnimating"    -- or "CBaseTrigger" for a trigger volume
ENT.PrintName = "Jumping melon"     -- name in the spawn menu; ENT.Spawnable = false hides it

local MODEL = "models/props_junk/watermelon01.mdl"

function ENT:Initialize()
  if ( _CLIENT ) then return end
  local allowed = self.IsPrecacheAllowed()
  self.SetAllowPrecache( true )
  self.PrecacheModel( MODEL )
  self:SetModel( MODEL )
  self.SetAllowPrecache( allowed )
  self:VPhysicsInitNormal( 6, 0, false )           -- 6 = SOLID_VPHYSICS
  self:SetNextThink( gpGlobals.curtime() + 1 )
end

function ENT:Think()                               -- runs once: ask again each time
  if ( _CLIENT ) then return end
  self:SetNextThink( gpGlobals.curtime() + 1 )
end

function ENT:Use( activator, caller, useType, value )
  local phys = self:VPhysicsGetObject()
  if ( phys ) then phys:Wake(); phys:SetVelocity( Vector( 0, 0, 300 ) ) end
end
```

Test it with `sv_cheats 1` and `ent_create <class>`, or from the spawn menu.

| Name | Where | Arguments | Return value used |
|---|---|---|---|
| `ClientThink` | client | - | - |
| `DrawModel` | client | flags: int | int |
| `EndTouch` | both | other: Entity | - |
| `Initialize` | both | - | - |
| `OnRemove` | both | - | - |
| `PassesTriggerFilters` | server | other: Entity | bool |
| `StartTouch` | both | other: Entity | - |
| `Think` | both | - | - |
| `Touch` | both | other: Entity | - |
| `Use` | server | activator: Entity, caller: Entity, useType: int, value: number | - |
| `VPhysicsUpdate` | server | physics: PhysObj | - |

`PassesTriggerFilters` is only for `CBaseTrigger`.

`OnRemove` (built in) runs when the entity is about to be removed, also at a map change, while
`self` is still valid. An error in it is reported and the removal goes on. An entity of the same
class cannot be spawned from inside it: it is removed at once. A `CBaseTrigger` calls it on the
server only.

```lua
function ENT:OnRemove()
  if ( _CLIENT ) then return end
  if ( IsValid( self.figure ) ) then UTIL.Remove( self.figure ) end
end
```

Create any entity from server code (`SB.SpawnObject` in part 9 also handles limits and undo):

```lua
local base = _R.CBaseEntity
local allowed = base.IsPrecacheAllowed()
base.SetAllowPrecache( true )
base.PrecacheModel( "models/props_c17/oildrum001.mdl" )
local ent = CreateEntityByName( "prop_physics" )
if ( IsValid( ent ) ) then
  ent:KeyValue( "model", "models/props_c17/oildrum001.mdl" )
  ent:SetAbsOrigin( Vector( 0, 0, 100 ) )
  ent:DispatchSpawn()
  if ( IsValid( ent ) ) then ent:Activate() end
end
base.SetAllowPrecache( allowed )
```

### Entity values

- `IsValid(ent)` or `ent:IsValid()`. `NULL` is an entity that is not there. `==` compares entities.
- Any field can be stored: `ent.owner_name = "x"`. It stays in that Lua state, is **not sent to
  the client**, and goes away with the entity.
- `ToBasePlayer(ent)` and `ToHL2MPPlayer(ent)` convert to a player. `type(ent)` is `"entity"`.
- Engine fields that can be read: `m_iHealth`, `m_iClassname`, `m_nModelIndex`; on players
  `m_nButtons`, `m_afButtonLast`, `m_afButtonPressed`, `m_afButtonReleased`, `m_flNextAttack`;
  on weapons `m_iClip1`, `m_iClip2`, `m_iPrimaryAmmoType`, `m_iSecondaryAmmoType`,
  `m_flNextPrimaryAttack`, `m_flNextSecondaryAttack`, `m_flTimeWeaponIdle`, `m_bFireOnEmpty`.
- Fields the server can write: `m_iHealth`, `m_nButtons`, `m_flNextAttack`, `m_iClip1`, `m_iClip2`,
  the two next-attack times and `m_flTimeWeaponIdle`. The client can write the clip and time
  fields of the weapon it is predicting. Writing another `m_` name only makes a Lua field.

## 6. Weapons (`lua/weapons/<class>/`)

`SWEP` is the global table. Missing fields come from `weapon_hl2mpbase_scriptedweapon`, which
behaves like the 357. A complete example is in
`scripts/hl2sb/examples/lua/weapons/weapon_example/shared.lua`.

```lua
SWEP.printname       = "Example Blaster"
SWEP.viewmodel       = "models/weapons/v_pistol.mdl"
SWEP.playermodel     = "models/weapons/w_pistol.mdl"
SWEP.anim_prefix     = "pistol"
SWEP.bucket          = 1          -- weapon slot, from 0
SWEP.bucket_position = 4
SWEP.clip_size       = 30         -- -1: no clip.  Also clip2_size
SWEP.default_clip    = 30         -- also default_clip2
SWEP.primary_ammo    = "Pistol"   -- "None" for no ammo
SWEP.secondary_ammo  = "None"
SWEP.damage          = 20
SWEP.SoundData       = { empty = "Weapon_Pistol.Empty", single_shot = "Weapon_Pistol.Single" }

function SWEP:PrimaryAttack()
  local ply = self:GetOwner()
  if ( ToBaseEntity( ply ) == NULL ) then return end
  if ( self.m_iClip1 <= 0 ) then self:Reload() return end
  self:WeaponSound( 1 )                               -- 0 empty, 1 single shot
  self:SendWeaponAnim( 180 )                          -- ACT_VM_PRIMARYATTACK
  ply:DoMuzzleFlash()
  ply:SetAnimation( 5 )                               -- PLAYER_ATTACK1
  self.m_flNextPrimaryAttack = gpGlobals.curtime() + 0.12
  self.m_iClip1 = self.m_iClip1 - 1
  ply:FireBullets( {
    m_iShots = 1, m_vecSrc = ply:Weapon_ShootPosition(),
    m_vecDirShooting = ply:GetAutoaimVector( 0.087 ),
    m_vecSpread = Vector( 0.02, 0.02, 0.02 ),
    m_iAmmoType = self.m_iPrimaryAmmoType, m_pAttacker = ply,
  } )
end

function SWEP:Reload()
  return self:DefaultReload( self:GetMaxClip1(), self:GetMaxClip2(), 182 )   -- ACT_VM_RELOAD
end

function SWEP:GetDrawActivity() return 171 end                               -- ACT_VM_DRAW
```

More fields: `weight`, `item_flags`, `showusagehint`, `autoswitchto`, `autoswitchfrom`,
`BuiltRightHanded`, `AllowFlipping`, `MeleeWeapon` (0 or 1 where they are flags),
`m_acttable` (list of `{ activity, player activity, required }`).

`FireBullets` also reads `m_flDistance`, `m_iDamage`, `m_iPlayerDamage`, `m_iTracerFreq`,
`m_nFlags`, `m_flDamageForceScale`, `m_pAdditionalIgnoreEnt` and `m_bPrimaryAttack`.

Weapon code runs on the server **and** on the owner's client. Put world changes inside
`if ( not _CLIENT ) then ... end`. Test with `sv_cheats 1` and `give <class>`.

| Name | Where | Arguments | Return value used |
|---|---|---|---|
| `CapabilitiesGet` | server | - | int |
| `Deploy` | both | - | bool |
| `DrawLargeWeaponBox` | client | selected: bool, xpos: int, ypos: int, boxWide: int, boxTall: int, selectedColor: Color, alpha: number, number: int | - |
| `DrawModel` | client | flags: int | int |
| `GetDrawActivity` | both | - | int (activity) |
| `Holster` | both | switchingTo: Weapon | bool |
| `Initialize` | both | - | - |
| `ItemBusyFrame` | both | - | `false` blocks the default |
| `ItemPostFrame` | both | - | `false` blocks the default |
| `Precache` | both | - | - |
| `PrimaryAttack` | both | - | - |
| `Reload` | both | - | bool |
| `SecondaryAttack` | both | - | - |

## 7. Gamemodes (`gamemodes/<name>/gamemode/`)

```lua
-- init.lua (server); cl_init.lua is the client's
include( "shared.lua" )
GM.__base = "deathmatch"     -- the default, and the only parent that is loaded

function GM:PlayerSpawn( ply )
  self.BaseClass.PlayerSpawn( self, ply )     -- only if the parent has this function
  ply:SetHealth( 200 )
end
```

Only `deathmatch` and the chosen gamemode are loaded, so a gamemode **cannot inherit from
`sandbox`**. To change the sandbox, write an addon that uses hooks and `SB`.

Start it with `gamemode <name>` in the console and then `map <map>`. A gamemode's name may hold
letters, digits, `_` and `-`. If it fails to load, the base gamemode runs instead.

## 8. Console, drawing, menus

```lua
require( "concommand" )
concommand.Create( "my_command", function( ply, cmd, argstring )   -- argstring is one string
  dbg.Msg( "hello " .. tostring( argstring ) .. "\n" )
end, "Help text", 0 )

local speed = ConVar( "my_speed", "10", _E.FCVAR.ARCHIVE, "Help text" )
speed:GetInt()                                     -- also GetFloat, GetBool, GetString, SetValue
cvar.FindVar( "sv_gravity" ):GetFloat()            -- check for nil if it may not exist
cvar.AddChangeCallback( "my_speed", "my_name", function( var, old, oldnumber ) end )
```

On the client `_E.FCVAR.ARCHIVE` is ignored: values of client variables are not saved.

A command made on the server can be typed by any player: check `ply` and every argument.

HUD text (client):

```lua
local font
hook.add( "HudViewportPaint", "my_hud", function()
  if ( not font ) then
    font = surface.CreateFont()
    surface.SetFontGlyphSet( font, "Verdana", 20, 600, 0, 0, 16 )   -- 16 = antialias
  end
  surface.DrawSetTextFont( font )
  surface.DrawSetTextColor( 255, 255, 255, 255 )
  surface.DrawSetTextPos( 16, UTIL.ScreenHeight() / 2 )
  surface.DrawPrintText( "Hello" )
end )
```

For windows use the Derma library below. These are the raw panels underneath it:

```lua
local PANEL = {}
function PANEL:Init( parent, name )
  self:SetSize( 300, 200 )
  self:SetPos( 100, 100 )
  self.button = vgui.Button( self, "Go", "Press me", self, "go" )   -- ..., signal target, command
  self.button:SetMouseInputEnabled( true )
  self.button:SetBounds( 20, 40, 120, 24 )
end
function PANEL:OnCommand( command )
  if ( command == "go" ) then self:SetVisible( false ) end
end
vgui.register( PANEL, "MyPanel", "Frame" )          -- an error if the name is taken

local panel = vgui.MyPanel( VGui_GetClientLuaRootPanel(), "MyPanel" )
panel:SetVisible( true )
panel:MakePopup()
```

- Always parent panels to `VGui_GetClientLuaRootPanel()` or a panel below it.
- **A new panel copies its parent's mouse setting.** Children made while the parent ignores the
  mouse ignore it too, so call `SetMouseInputEnabled( true )` on them.
- Panel functions a script can define: `Init`, `Paint`, `PaintBackground`, `PerformLayout`,
  `OnThink`, `OnCommand`, `OnMousePressed`, `OnMouseWheeled`, `ApplySchemeSettings`.
- `vgui.register` fails when a file is run twice in one map. Guard with `if ( not vgui.MyPanel )`.

### Windows: the Derma library (client)

`vgui.Create`, `vgui.Register` and the common Derma controls of Garry's Mod are there for
every gamemode's client scripts (`lua/includes/modules/derma/`). Create windows from a console
command, a hook or a key, not at file level.

```lua
require( "concommand" )
local frame
concommand.Create( "my_window", function()
  if IsValid( frame ) then frame:Remove() end
  frame = vgui.Create( "DFrame" )
  frame:SetTitle( "Notes" )
  frame:SetSize( 400, 300 )
  frame:Center()
  frame:SetSizable( true )
  frame:MakePopup()                      -- mouse and keyboard; without it nothing can be clicked

  local button = vgui.Create( "DButton", frame )
  button:Dock( BOTTOM )
  button:SetText( "Count" )

  local text = vgui.Create( "DTextEntry", frame )
  text:Dock( FILL )
  text:SetMultiline( true )
  text:SetPlaceholderText( "Type here" )

  function button:DoClick()
    Derma_Message( #text:GetValue() .. " bytes", "Count" )
  end
end, "Open the notes window", 0 )
```

The keyboard goes to the window while it is open and back to the game when it is removed or
hidden. `frame:Close()` removes it (`SetDeleteOnClose( false )` hides instead). A complete
program is `scripts/hl2sb/examples/lua/game/client/texteditor.lua` (console: `texteditor`).

**Colours:** a label with no `SetTextColor` is dark on a panel and white straight on a window
(a `DFrame` that still has its own `Paint` and background). `SetBackgroundColor` also works on
`DTextEntry` and `RichText`; the caret and disabled text of a field follow its text colour.

**Every panel:** `SetPos`, `SetSize`, `SetWide`, `SetTall`, `GetPos`, `GetSize`, `Center`,
`SetVisible`, `Remove`, `IsValid`, `Clear`, `Add(class)`, `GetChildren`, `GetParent`, `SetParent`,
`Dock(FILL|LEFT|RIGHT|TOP|BOTTOM)`, `DockMargin(l,t,r,b)`, `DockPadding(l,t,r,b)`,
`InvalidateLayout(now)`, `SizeToChildren(w,h)`, `SetEnabled`, `SetMouseInputEnabled`,
`SetKeyboardInputEnabled`, `RequestFocus`, `MoveToFront`, `SetBackgroundColor`, `CursorPos`,
`IsHovered`, `MouseCapture(bool)`, `SetCursor("hand"|"ibeam"|"arrow"|"sizenwse"|...)`.
Override: `Init`, `Paint(w,h)`, `PerformLayout(w,h)`, `Think`, `OnRemove`, `OnMousePressed(code)`,
`OnMouseReleased(code)`, `OnCursorEntered`, `OnCursorExited`, `OnCursorMoved(x,y)`,
`OnMouseWheeled(delta)` (return true when handled). Replacing `Paint` keeps a label's text.

| Control | Methods | Callbacks |
|---|---|---|
| `DFrame` | `SetTitle`, `MakePopup`, `Close`, `SetDraggable`, `SetSizable`, `ShowCloseButton`, `SetDeleteOnClose`, `SetMinWidth`, `SetMinHeight` | `OnClose` |
| `DPanel` | `SetPaintBackground`, `SetBackgroundColor` | |
| `DLabel` | `SetText`, `SetFont`, `SetTextColor`, `SetDark`, `SetBright`, `SetWrap`, `SetAutoStretchVertical`, `SetContentAlignment(1-9)`, `SetTextInset`, `SizeToContents` | |
| `DButton` | as DLabel, `SetEnabled`, `SetSelected` | `DoClick`, `DoRightClick`, `DoDoubleClick` |
| `DTextEntry` | `GetValue`/`GetText`, `SetValue`/`SetText`, `SetMultiline`, `SetEditable`, `SetNumeric`, `SetTextHidden`, `SetPlaceholderText`, `SetFont`, `SetTextColor`, `SetBackgroundColor`, `SetSelectionColors(text,back)`, `SetMaximumCharCount`, `SetLineWrap`, `SetTabInsert(spaces)`, `SetUpdateOnType`, `SetVerticalScrollbarEnabled`, `InsertText`, `GetCaretPos`, `SetCaretPos`, `GetCaretLineColumn`, `GetSelection`, `SetSelection(from,to)`, `GetSelectedText`, `SelectAllText`, `SelectNone`, `Undo`, `GotoTextStart`, `GotoTextEnd`, `GetNumLines`, `GetTextLength`, `RequestFocus`, `HasFocus` | `OnChange`, `OnValueChange(text)`, `OnEnter`, `OnGetFocus`, `OnLoseFocus`, `OnKeyCodeTyped(key)` (true swallows), `AllowInput(char)` (true blocks) |
| `RichText` (a log to read) | `AppendText`, `SetText`, `InsertColorChange(r,g,b,a)`, `GotoTextEnd`, `GetText`, `SetFont`, `SetBackgroundColor` | |
| `DScrollPanel` | `AddItem`, `vgui.Create(class, scroll)` or `scroll:Add`, `GetCanvas`, `GetVBar`, `ScrollToChild`, `Clear` | |
| `DCheckBox`, `DCheckBoxLabel` | `SetChecked`, `GetChecked`, `SetValue`, `SetText`, `SizeToContents` | `OnChange(bool)` |
| `DComboBox` | `AddChoice(text,data,select)`, `ChooseOptionID`, `GetSelected`, `SetValue`, `Clear` | `OnSelect(index,text,data)` |
| `DermaMenu()` | `AddOption(text,func)`, `AddSpacer`, `AddSubMenu(text)`, `Open(x,y)`; option: `SetIsCheckable`, `SetChecked`, `SetEnabled` | option `OnChecked(bool)` |
| `DMenuBar` | `AddMenu(name)` returns a DMenu | |
| `DListView` | `AddColumn(name)`, `AddLine(...)`, `GetLines`, `RemoveLine`, `Clear`, `GetSelected`, `GetSelectedLine`, `SortByColumn`, `SetMultiSelect`; line: `GetColumnText(i)` | `OnRowSelected(id,line)`, `DoDoubleClick(id,line)`, `OnRowRightClick(id,line)` |
| `DPropertySheet` | `AddSheet(name,panel)`, `SetActiveTab`, `SwitchToName` | `OnActiveTabChanged` |
| `DNumSlider` | `SetText`, `SetMin`, `SetMax`, `SetDecimals`, `SetValue`, `GetValue` | `OnValueChanged(number)` |
| `DSlider` | `SetSlideX`, `GetSlideX` (0 to 1) | `OnValueChanged` |
| `DImage` | `SetImage(material below materials/, no PNG)`, `SetImageColor`, `SetKeepAspect` | |
| `DProgress` | `SetFraction(0-1)` | |
| `DCategoryList`, `DCollapsibleCategory` | `list:Add(name)` gives a category; `category:Add(text)` a button; `SetContents`, `SetExpanded` | `OnToggle` |
| `DTree` | `AddNode(text)`, `node:AddNode`, `node:SetExpanded`, `GetSelectedItem` | `OnNodeSelected(node)`, `node.DoClick` |

Dialogs: `Derma_Message(text,title,button)`, `Derma_Query(text,title,b1,f1,b2,f2,...)` (4 pairs),
`Derma_StringRequest(title,text,default,onEnter(text),onCancel)`.

Own classes: `vgui.Register("MyPanel", PANEL, "DPanel")`, then `vgui.Create("MyPanel", parent)`.
Fonts: `surface.CreateFont("MyFont", { font = "Arial", size = 18, weight = 700 })`, then
`label:SetFont("MyFont")`. Ready made: `DermaDefault`, `DermaDefaultBold`, `DermaLarge`, `DermaMono`.
Drawing: `draw.SimpleText(text,font,x,y,color,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)`, `draw.DrawText`,
`draw.RoundedBox(radius,x,y,w,h,color)`, `surface.SetDrawColor`, `surface.DrawRect(x,y,w,h)`,
`ScrW()`, `ScrH()`.

Different from Garry's Mod or missing: no tooltips, icons, animations, `DHTML`, model panels,
colour mixer, `SetConVar`/`SetConsoleCommand` on controls, drag and drop, or PNG images. Text
positions count characters from 0. `OnChange` also follows `InsertText` and `Undo` but not
`SetText`. Unwrapped lines scroll sideways only with the caret (no horizontal bar). Scripts
cannot read or write the clipboard; the player's own Ctrl+C/V/X and right click menu work.

### HTTP (server and client)

```lua
http.Fetch( "https://example.com/", function( body, size, headers, code )
  print( code .. ": " .. size .. " bytes" )
end, function( reason ) print( "failed: " .. reason ) end )

http.Post( "https://example.com/score", { name = "me", score = "10" }, function( body ) end )

HTTP{ url = "https://example.com/api", method = "PUT", type = "application/json",
      body = util.TableToJSON( { a = 1 } ), headers = { ["X-Key"] = "value" }, timeout = 20,
      success = function( code, body, headers ) local data = util.JSONToTable( body ) end,
      failed = function( reason ) end }          -- HTTP returns false, reason if not queued
```

The game does not wait: callbacks run on a later frame. A request still running when the map
changes or the game quits is dropped without a callback. An answer with any status code, also
404, is a success. Limits: `http`/`https` only, **public addresses only** (not this computer or
the local network, also after a redirect; 5 redirects), answers up to 16 MB, sent bodies 4 MB,
timeout 60 s (at most 300), 6 requests at a time and 64 waiting. No proxy, cookies or Windows
logon. `Host`, `Content-Length`, `Connection` and the like cannot be set. The person at the
computer can set `sb_http 0` (off) or, for developing against a local server,
`sb_http_allow_local 1`; scripts cannot. On a dedicated server that is asleep because nobody is
on it (`sv_hibernate_when_empty`), answers wait until someone joins.

`util.JSONToTable(text)` returns nil for bad JSON (64 levels at most); `null` entries are left
out. `util.TableToJSON(table, pretty)`.

### Messages between client and server (built in)

```lua
-- server
sbnet.Receive( "shop_buy", function( ply, text )
  -- check ply and text: a changed client can send anything
  sbnet.Send( ply, "shop_answer", "bought " .. text )   -- nil instead of ply: everyone
end )
-- client
sbnet.Receive( "shop_answer", function( ply, text ) print( text ) end )   -- ply is nil
sbnet.SendToServer( "shop_buy", "crate" )
```

`SendToServer` and `Send` return `true`, or `false` and why not. `Receive( name, nil )` removes a
receiver. A name is 1 to 64 printable characters without spaces; the text is any bytes, at most
256 KB. Messages arrive whole and in order, on a later frame; a message nothing receives is
dropped. A large one takes time: at most 64 KB a second to the server (less at a low frame rate), 128 KB a second to a client.

- To the server a script can have 64 messages or 1 MB waiting, to one client 256 or 4 MB.
- The server takes from one player at most a burst of 60 messages, then 30 a second, and 768 KB,
  then 96 KB a second, and 4 unfinished transfers, which are dropped after 15 s. The client's own
  pacing stays below that; what exceeds it (a changed client) is dropped with a console warning.
- What is waiting when the map changes or a player leaves is dropped. Nothing is kept for players
  who join later, and bots have no client to send to.

### Text in the world

A text every player sees, also players who join later (server):

```lua
local ent = text3d.Create{
  pos = Vector( 0, 0, 64 ), text = "Shop\nopen", color = Color( 255, 220, 0, 255 ),
  size = 10,                      -- height of one line in units
  font = "title",                 -- "default", "bold", "mono", "title"
  facing = "billboard",           -- "billboard", "upright" (turns around the vertical axis only), "fixed"
  angle = QAngle( 0, 90, 0 ),     -- for "fixed": the way the front faces
  doublesided = true, distance = 2048, owner = ply }   -- owner: undo and clean up remove it
ent:SetText( "Closed" )
ent:SetFacing( "fixed", QAngle( 0, 0, 0 ), false )   -- mode, angle, relative to the parent
ent:Follow( npc, Vector( 0, 0, 82 ) )                -- parent with an offset; Follow(nil) lets go
UTIL.Remove( ent )
```

`QAngle(0,0,0)` in "fixed" mode: the text stands upright, its front faces +X, and someone at +X
looking back reads it left to right. Yaw turns it, pitch tips it, roll rolls it. With
`relative = true` the angle is measured from the parent, so the text turns with it. With
`doublesided` the back shows the text readable (not mirrored); without it the back is empty. The
text is centred and stands on its position. Also `SetColor`, `SetSize`, `SetFont`,
`SetDoubleSided`, `SetMaxDistance`. At most 64 texts and 511 bytes each. They are not saved
with sandbox saves.

Drawing your own (client), as in Garry's Mod:

```lua
hook.add( "PostDrawTranslucentRenderables", "my_sign", function()
  local pos = Vector( 0, 0, 80 )
  cam.Start3D2D( pos, cam.AngleToViewer( pos, false ), 0.25 )   -- or a fixed QAngle
    draw.RoundedBox( 8, -100, -40, 200, 40, Color( 0, 0, 0, 200 ) )
    draw.SimpleText( "Hello", "DermaLarge", 0, -20, Color( 255, 255, 255, 255 ), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER )
  cam.End3D2D()
end )
```

One pixel is `scale` units, x runs along the angle's forward and y along its right.
`cam.AngleToViewer(pos, upright)` turns it to the player; `cam.TextAngle(QAngle)` is the
upright angle with a front facing that way, as in `text3d`. `cam.EyePos()`. `cam.Start3D2D` only
works in this hook. Walls hide the drawing. Draw for the front: from behind, text may not show
(`cam` has no double-sided mode; `text3d` does). World drawings are lit by the scene's
post-processing, so they look dimmer than the same colours on the HUD.

### Downloaded audio

```lua
-- client
sound.PlayURL( "https://example.com/bell.ogg", "3d noplay", function( channel, errorId, errorName )
  if not channel then print( errorName ) return end
  channel:SetPos( _R.CBasePlayer.GetLocalPlayer():GetAbsOrigin() )
  channel:SetVolume( 0.5 )
  channel:Play()
end )

-- server: everyone, or players = ply / { ply1, ply2 }
local id = sbaudio.Play{ url = "https://example.com/bell.wav", entity = npc, volume = 0.8, delay = 2 }
sbaudio.Play{ url = url, pos = Vector( 0, 0, 64 ) }
sbaudio.Stop( id )                 -- nil stops all
```

WAV (8 or 16 bit PCM) and OGG Vorbis, one or two channels; no MP3. The header decides what a
file is. Flags: `3d`, `mono`, `noplay` (`noblock` is accepted and ignored).
At most 4 downloads run at once: a fifth `PlayURL` is refused. Channel: `Play`,
`Pause`, `Stop` (frees it), `SetVolume`, `GetVolume`, `SetPos`, `SetTime`, `GetTime`,
`GetLength`, `GetState` (0 stopped, 1 playing, 2 paused), `IsValid`. No looping, FFT or tags.
Volume is also subject to the player's `volume`.

- On an entity it plays on the entity's voice channel. Faces do not move by themselves.
- `sbaudio.Play` sends the address (under 190 characters) and each client downloads it itself.
  It starts `delay` seconds later (default 1); a client that gets the file later joins at the
  matching place, or skips it when it is already over. Players who join afterwards get nothing.
- All the HTTP rules apply, plus: 32 MB and 10 minutes a file, 4 loading and 16 loaded sounds,
  6 server requests in 10 seconds. A player can refuse a server's sounds with `sb_audio_server 0`.
- Files are kept in `hl2sb/cache/sbaudio` under made-up names until the map changes or the game
  quits. Scripts cannot read them.

### The optional module `sb_extras`

The functions below are in `hl2sb/bin/sb_extras.dll` (`sb_extras.so` on Linux), which a game can be without. Then they are
`nil` and everything else works. A script checks for one of them:

```lua
if sbtts then                                  -- server
  sbtts.Speak{ text = "Hello", entity = npc }
end
if sound.PlayData then end                     -- client (there is no sbtts there)
if sbaudio and sbaudio.Envelope then end       -- either side
```

The server and each player have the module or not on their own: a player without it hears
nothing of `sbaudio.PlayData` or `sbtts` and notices nothing else.

**Audio from bytes**, for example the answer of an `HTTP` request:

```lua
-- server: players = ply or a list, nil for everyone
local id, why = sbaudio.PlayData{ data = body, players = ply, entity = npc, volume = 1, delay = 0 }
sbaudio.Stop( id )
-- client
sound.PlayData( body, "3d noplay", function( channel, errorId, errorName ) end )
```

WAV and OGG as for `PlayURL`, 32 MB and 10 minutes at most. `PlayData` returns `nil` and why
when the bytes are not a sound or a limit is reached: 6 sounds in 10 seconds for a player, 8
waiting to be sent. `sound.PlayData` reports to its callback before it returns (error 2: not a
sound, 3: too many, 6 in 10 seconds or 16 loaded). The server's bytes are sent to the client, so
a large file starts late: about 8 s a megabyte. It then plays from its beginning rather than
joining late, so players hear it at different times. A client with `sb_audio_server 0` takes
nothing.

**Loudness:**

```lua
local levels, seconds = sbaudio.Envelope( data_or_path, 20 )   -- or nil, why
local now = channel:GetLevel()                                 -- client, 0 to 1
```

`Envelope` takes the bytes of a sound or a `.wav`/`.ogg` path starting with `sound/`, and 5 to
100 steps a second. `levels[i]` is the RMS of step `i`, scaled so the loudest step is 1 (all 0
for near silence). `GetLevel` is the unscaled peak of the next 0.05 s of a playing channel, 0
when it is not playing. Decoding happens at once: minutes of OGG make the game hitch.

**Speech** (server; the Windows voices, on Linux those of eSpeak NG if it is installed; no program is started):

```lua
local voices = sbtts.Voices()                  -- { "Microsoft David Desktop - English (United States)", ... }
local ok, id = sbtts.Speak{                    -- or false, why
  text = "Welcome.", voice = "zira",           -- part of a voice's name, optional
  rate = 0,                                    -- -10 to 10
  entity = npc,                                -- optional: speaks from it
  steps = 20,                                  -- of levels, 5 to 100 a second
  done = function( seconds, levels ) end }     -- or done( nil, why )
```

Every player hears it. The text is at most 1000 bytes of UTF-8 and is read as plain text: SAPI
and SSML tags are not interpreted. 8 can wait, and they count towards the 6 sounds in 10
seconds. `done` runs when the sound has been sent (after 60 s at the latest), so a mouth moved
from then on is about in time; `levels` are as from `Envelope`. A map change drops what waits,
without `done`. `id` is the sound's number: `sbaudio.Stop( id )` stops it, also before it was
made (`done` is then not called).

**Microphone** (client). Any client script can record while the module is installed,
also one a server supplies.

```lua
local ok, why = sbmic.Start()     -- 16 kHz, 16 bit, one channel
local wav, why = sbmic.Stop()     -- the WAV bytes, or nil
sbmic.IsRecording()  sbmic.Available()
```

At most 60 s are kept. A map change or disconnect stops it and drops what was recorded.

**One-shot gestures** on an animated figure (server):

```lua
local seconds, why = sbox.PlayGesture( ent, ent:LookupSequence( "g_wave" ), 1, 0.2, 0.2 )
```

`weight` (0 to 1, default 1), `blendIn` and `blendOut` in seconds (default 0.2). It plays once on
the highest empty layer and empties it afterwards, so the layers a script fills from 1 are left
alone. The same gesture again starts it anew on its layer.

## 9. The sandbox gamemode

The code is in `scripts/hl2sb/content/gamemodes/sandbox/gamemode/`. Names below exist only while
the `sandbox` gamemode runs.

### Lists (both sides), `spawnlists.lua`

`SBLists` holds `prop`, `ragdoll`, `npc`, `npcweapons`, `weapon`, `thruster`, `wheel`, `button`,
`balloon`, `hoverball`, `dynamite`, `light`, `colors`, `tools`. `SBFind( list, id )` finds an entry.
Scripted weapons and entities appear in the menu by themselves.

`SBGModLists` (`spawnlists_gmod.lua`, generated) holds Garry's Mod's prop categories; the menu shows
only the models that are installed. Any installed model can be spawned without being in a list, by
an id: `SBModelId( path, skin, bodygroups )` makes it (`"m0123abcd"`, optionally `.s1` and `.B010`),
`SBParseModelId( id )` takes it apart into key, skin and body groups.

### Server functions

| Function | Does |
|---|---|
| `SB.SpawnObject( ply, cat, id, pos, ang, opts )` | create a list entry; returns record, or nil and the reason |
| `SB.SpawnAtAim( ply, cat, id, weapon )` | the same where the player looks |
| `SB.ModelEntry( id )` | what a model id spawns as: a table with `model`, `kind` (`prop`, `ragdoll` or `effect`), `class`; or nil and the reason |
| `SB.Animate( ply, ent )` | replace a thing by an upright animated figure without physics; returns it, or nil and the reason |
| `SB.Owner( ply )` | the player's user id, kept in `ent.sb_owner` and in records. What a player made stays when they leave |
| `SB.IsHost( ply )` | whether the game runs on that player's computer; false for everyone on a dedicated server |
| `SB.EyeTrace( ply, distance )` | trace from the eyes, or nil |
| `SB.Link( ply, kind, a, b, wa, wb, axis, params, opts )` | constraint; `a`/`b` nil means the world, `wa`/`wb` world points |
| `SB.Unlink`, `SB.ReloadUnlink( ply, tr, kinds )` | remove constraints |
| `SB.Target( tr )`, `SB.TwoPicks( ply, tr, fn )` | tool helpers: what was hit; collect two clicks, then `fn( a, b )` |
| `SB.Add`, `SB.Remove`, `SB.Undo`, `SB.Cleanup`, `SB.CheckLimit`, `SB.NewGroup` | records, undo and limits (`sbox_max<kind>s`) |
| `SB.Save`, `SB.Load`, `SB.Snapshot`, `SB.Restore` | saved contraptions |
| `SB.AddAction( name, fn, limited )` | handle a request from the client's menu |

A model without collision data gets a box of its bounds as its body (class `sb_boxprop`, which becomes
a `prop_physics`). If it is flat or huge it becomes an effect (`sb_effect`): no collision, moved only by the
physics gun, which takes it by its origin (a green halo while that gun is out).

`SBLists.npcweapons` are the weapons the menu offers for NPCs, `SBLists.npcarms[ npc id ]` those each NPC can use
(no entry: it holds none). `SB.NPCWeapon( info, choice )` returns what to give, or nil and why not; an unusable
choice gives the usual weapon, a name not in the list is refused. The menu request `ai 1` / `ai 0` (host only)
sets `sb_ai_disabled` (default 0, replicated): NPCs do not think, but can be damaged, removed and carried.
`sb_friendlyfire` (default 1, server): NPCs can be hurt by their friends; 0 restores Half-Life 2's immunity.
`sbox.NPCWeapon( npc )` returns the class and clip of its weapon, `sbox.PhysgunGrab( ply )` (server;
`sbox.PhysgunGrab()` on the client) the entity, physics object and point the physics gun holds, and
`sbox.PhysicsPositions( ent )` the positions of its physics objects.

Limits per player are server console variables: `sbox_maxprops` 500, `sbox_maxragdolls` 32,
`sbox_maxeffects` 100, `sbox_maxnpcs` 24, `sbox_maxsents` 50, `sbox_maxconstraints` 200,
`sbox_maxanims` 16, and one for each kind of tool part. Near 1700 entities on the map nothing more
is spawned, whatever the limits say: the engine stops at 2048.

Create things through `SB.SpawnObject` and `SB.Link`, so that undo, cleanup, limits and saves
know about them.

### Client to server request

The `Initialize` hook is a good place for `SB.AddAction`: by then `SB` exists.

```lua
-- lua/game/server/heal.lua
hook.add( "Initialize", "heal_action", function()
if ( not SB ) then return end                      -- another gamemode
SB.AddAction( "heal", function( ply, args )        -- args: list of strings, sent by a player
  local amount = tonumber( args[ 1 ] )
  if ( not amount or amount < 1 or amount > 100 ) then return false, "bad amount" end
  ply:SetHealth( math.min( 100, ply:GetHealth() + amount ) )
  return true, "healed"
end, true )
end )

-- client
engine.RequestSandbox( "heal", "25" )   -- 1 to 8 arguments, up to 32 of A-Z a-z 0-9 _ . - each
```

Never trust `args`. Requests are rate limited.

Actions that exist: `spawn <category> <id> [weapon]` (category `prop`, `ragdoll`, `npc`, `sent`, or
`model` with a model id), `give <weapon>`, `undo`, `removeall` (own things), `cleanup` and
`removeeverything` (host only; the second also takes corpses, gibs and dropped items), `save <name>`,
`load <name>`, `tool <id>`, `set ...`, `power ...`, `anim <entindex> <layer> <sequence>` (-1 empties the
layer), `animstop <entindex>`.

### The `sbox` library

C++ helpers of the sandbox. They exist in every gamemode of `hl2sb`.

| Function | Side | Does |
|---|---|---|
| `sbox.Models()` | both | sorted list of the paths of all installed models |
| `sbox.ModelKey( path )`, `sbox.FindModel( key )` | both | path to key and back (nil if not installed) |
| `sbox.ModelInfo( path )` | server | precaches it; `{ solids, ragdoll, mins, maxs }`, or nil and the reason |
| `sbox.InitBoxPhysics( ent, mins, maxs, mass )` | server | gives an `sb_boxprop` its body; true if it worked |
| `sbox.SetBodygroups( ent, "B010" )` | server | one digit for each body group |
| `sbox.FindEffect( ply )` | server | the effect the player aims at, or nil |
| `sbox.CanAnimate( ent )` | server | true, or false and the reason |
| `sbox.Animate( ent, yaw )` | server | replaces it by an animated figure and returns that, or nil and the reason. Prefer `SB.Animate` |
| `sbox.SetLayer( ent, layer, sequence )` | server | plays a looping sequence number; layer 0 is the base, 1 to 15 lie over it, sequence -1 empties |
| `sbox.GetLayer( ent, layer )`, `sbox.GetLayerCycle( ent, layer )` | server | what plays there (-1 for nothing), how far it is |
| `sbox.PlayGesture( ent, sequence, weight?, blendIn?, blendOut? )` | server | **needs sb_extras**: plays a sequence once on a free layer; seconds, or nil and why |
| `sbox.SetHealth( ent, health )` | server | the figure takes damage from now on; at 0 it becomes a ragdoll, the hook `AnimatedKilled( figure, ragdoll, attacker )` runs and the figure is removed |
| `sbox.StopAll( ent )`, `sbox.SequenceCount( ent )`, `sbox.IsAnimated( ent )` | server | |
| `sbox.ShowAnimations( ply, ent )` | server | opens the list of animations for that player |
| `sbox.StepSound( ply, surface )` | server | plays the footstep of that surface, returns the sound |
| `sbox.IsMapEntity( ent )`, `sbox.RemoveClutter()` | server | whether the map made it; remove corpses, gibs and dropped items, returns how many |
| `sbox.IconState( model )` | client | asks for a model's picture: `"waiting"`, `"ready"` or `"failed"` |
| `sbox.DrawModelIcon( model, x, y, size )` | client | draws it; only in a panel's `Paint` |
| `sbox.Sequences( entindex )` | client | model name and `{ { name =, gesture = }, ... }`; nothing while the client does not have it |
| `sbox.AnimTarget()` | client | entindex, serial number and layers of the figure whose list was opened |
| `sbox.EffectHalos()` | client | `{ { x =, y =, distance = }, ... }`, screen positions of the effects |
| `sbox.SearchBox( panel, x, y, w, h )`, `HideSearchBox()`, `SearchText()`, `SetSearchText( text )` | client | the menu's one text field; `SearchText` returns the text and whether it is being typed in |
| `sbox.Clock()` | client | seconds, to time drawing code |

```lua
-- server: stand up what the player looks at and let it walk and wave
local function dance( ply )
  local tr = SB.EyeTrace( ply )
  local target = tr and SB.Target( tr )
  if ( not target or not target.ent ) then return end
  local ent, why = SB.Animate( ply, target.ent )
  if ( not ent ) then print( why ) return end
  sbox.SetLayer( ent, 0, ent:LookupSequence( "walk_all" ) )
  local wave = ent:LookupSequence( "g_wave" )
  if ( wave >= 0 ) then sbox.SetLayer( ent, 1, wave ) end
end
```

An animated figure is a new entity: do not keep using the old one. Figures are not saved.
Undo removes the figure and does not bring the original back.

### Faces and lip sync

Every entity has these methods; the names are Garry's Mod's. They work on NPCs, players, animated
figures (`SB.Animate`) and `prop_ragdoll`, if the model has a face. On the server everybody sees
the result, on the client only that player.

| Method | Does |
|---|---|
| `ent:GetFlexNum()` | number of controllers, 0 for a model without a face |
| `ent:GetFlexName( i )`, `ent:GetFlexIDByName( name )` | number (from 0) to name and back; nothing if there is none |
| `ent:GetFlexBounds( flex )` | lowest and highest weight, mostly 0 and 1 |
| `ent:SetFlexWeight( flex, weight )` | poses one controller, by number or name; clamped to the bounds. Returns false if the model has none like it. The pose **stays**, over the AI and the engine's own lip movement, until `ent:SetFlexWeight( flex, nil )` |
| `ent:GetFlexWeight( flex )` | the weight now |
| `ent:SetEyeTarget( position )` | the eyes look at that place in the world; `nil` lets go |
| `ent:ClearFlex()` | lets go of the whole face |
| `sbox.EntityByIndex( n )` | client: the entity with that `entindex()`, NULL if it is not there |

Controllers of Half-Life 2's people for speech: `jaw_drop`, `right_part` and `left_part` (lips
apart), `right_mouth_drop` and `left_mouth_drop`, `right_funneler`/`left_funneler` ("oh"),
`right_puckerer`/`left_puckerer` ("oo"), `right_stretcher`/`left_stretcher` ("ee"),
`right_corner_puller`/`left_corner_puller`, `smile`, `presser` (closed: m, b, p), `lower_lip`,
`bite` (f, v). `jaw_drop` alone hardly shows: part the lips with it. Others: `blink`,
`right_lid_closer`, `right_inner_raiser`, `right_outer_raiser`, `right_lowerer` (brows).

**Precache every sound first**, with a dot and not a colon: `_R.CBaseEntity.PrecacheSound( "my/line.wav" )`
for a file, `_R.CBaseEntity.PrecacheScriptSound( "npc_citizen.hi01" )` for a sound script entry. Without
it nobody hears the sound and no lips move, while `EmitSound` still returns its length; the console
says "not precached".

Half-Life 2's own speech files contain their lip movement: a precached
`npc:EmitSound( "vo/npc/male01/question07.wav" )` moves the mouth by itself, so do not pose the mouth
then. For other sounds the script needs to know
what is said when; there is no function that gives the loudness of a playing sound. Get the times
from the audio beforehand and play them back:

```lua
-- server: a line is a sound and what the mouth does at which second
local shapes = {
  rest = {},
  ah = { jaw_drop = 1, right_part = 1, left_part = 1, right_mouth_drop = 0.7, left_mouth_drop = 0.7 },
  oh = { jaw_drop = 0.6, right_funneler = 1, left_funneler = 1, right_part = 0.6, left_part = 0.6 },
  ee = { right_stretcher = 0.8, left_stretcher = 0.8, right_part = 1, left_part = 1, jaw_drop = 0.2 },
  mm = { presser = 0.8 },
}
local used = { "jaw_drop", "right_part", "left_part", "right_mouth_drop", "left_mouth_drop",
  "right_funneler", "left_funneler", "right_stretcher", "left_stretcher", "presser" }
local talking = {}

function Say( ent, sound, keys )                     -- keys: { { 0, "ah" }, { 0.2, "mm" }, ... }, the last is "rest"
  _R.CBaseEntity.PrecacheSound( sound )             -- better earlier, when the map starts
  ent:EmitSound( sound )
  talking[ ent:entindex() ] = { ent = ent, keys = keys, start = gpGlobals.curtime() }
end

hook.add( "Think", "my_lipsync", function()
  for id, t in pairs( talking ) do
    local time, last = gpGlobals.curtime() - t.start, t.keys[ #t.keys ]
    if ( not IsValid( t.ent ) ) then
      talking[ id ] = nil
    elseif ( time > last[ 1 ] + 0.2 ) then
      for _, flex in ipairs( used ) do t.ent:SetFlexWeight( flex, nil ) end
      talking[ id ] = nil
    else
      local shape = shapes.rest
      for _, key in ipairs( t.keys ) do
        if ( key[ 1 ] <= time ) then shape = shapes[ key[ 2 ] ] end
      end
      for _, flex in ipairs( used ) do               -- glide there instead of jumping
        local now = t.ent:GetFlexWeight( flex ) or 0
        t.ent:SetFlexWeight( flex, now + ( ( shape[ flex ] or 0 ) - now ) * 0.35 )
      end
    end
  end
end )
```

### Adding a tool

1. In `spawnlists.lua`, next to the others:

   ```lua
   add { id = "heavy", name = "Heavy",
     help = { "Left: make it heavy" }, reload = "Reload: nothing",
     settings = { num( "mass", "Mass", 500, 1, 5000, 25 ), bool( "wake", "Wake it", true ) } }
   ```

   Settings: `num( key, name, default, min, max, step )`, `bool( key, name, default )`,
   `choice( key, name, values, default )`. The menu page is made from them.
2. Make `toolgun/heavy.lua` (server):

   ```lua
   SB.Tools.heavy = {
     left = function( ply, tr, cfg )               -- also right and reload, same arguments
       local target = SB.Target( tr )
       if ( not target or not target.ent ) then return false, "aim at a thing" end
       local phys = target.ent:VPhysicsGetObject()
       if ( not phys ) then return false, "it has no physics" end
       phys:SetMass( cfg.mass )
       if ( cfg.wake ) then phys:Wake() end
       return true, "done"
     end,
   }
   ```

   `cfg` holds the settings, already checked against the list. Compare `toolgun/weld.lua` (two
   clicks) and `toolgun/balloon.lua` (placing a part, `preview` for the ghost).

## 10. What does not exist, and what to do instead

| Missing | Instead |
|---|---|
| Timers | store a time and compare with `gpGlobals.curtime()` in a `Think` hook, see below |
| Garry's Mod's `net` library | `sbnet` (part 8): a name and a string. `util.TableToJSON` for tables |
| Networked Lua variables | the same |
| Sending Lua files to players | every player needs the same files. A client without the script of one of the server's weapons is disconnected with a message |
| Hot reload | `lua_dofile` for a quick try, map reload for the real thing |
| Files on the client | the server's `filesystem` |

```lua
local queue = {}
function After( seconds, fn ) queue[ #queue + 1 ] = { at = gpGlobals.curtime() + seconds, fn = fn } end
hook.add( "Think", "my_timers", function()
  local now = gpGlobals.curtime()
  for i = #queue, 1, -1 do
    if ( queue[ i ].at <= now ) then
      local job = table.remove( queue, i )
      local ok, err = pcall( job.fn )              -- an error must not kill the hook
      if ( not ok ) then dbg.Warning( tostring( err ) .. "\n" ) end
    end
  end
end )
```

## 11. Finding out what went wrong

- `hl2sb/lua_debug.log` has all Lua output, errors and loaded scripts (`lua_debug_log 1`, the
  default). The same error is written three times at most.
- Console: `lua_dostring <code>` (server), `lua_dostring_cl <code>` (client), `lua_dofile <file>`,
  `lua_dofile_cl <file>`, `lua_dumpstack`, `lua_dumpstack_cl`.
- `print(...)`, `dbg.Msg( text )` (add `"\n"`), `dbg.Warning( text )`, `table.print( t )`.
- To see whether a function exists:
  `lua_dostring for k in pairs( _R.CBaseEntity ) do print( k ) end`.
- Two players: `scripts/hl2sb/test_mp.ps1` hosts a game and joins it with a second copy. Test new code this
  way too: on your own server many mistakes stay hidden, such as reading a server variable on the client.
- Automatic tests: `scripts/hl2sb/tests/`, run by `scripts/hl2sb/test_lua.ps1`. A test file uses
  `T.ok( id, description, fn )` and its id must also be in `tests/manifest.txt`.

| Message or symptom | Usual cause |
|---|---|
| `attempt to index a NULL entity` | a stored entity was removed: check `IsValid` |
| `attempt to call method 'SetX' (a nil value)` | not in part 12, or a server method on the client |
| `only for the local player's weapon while it runs` | a prediction function was kept and called later |
| Worked once, then never again | the hook raised an error and was removed |
| Entity is invisible or not created | the model was not precached |
| Menu buttons do not react | `SetMouseInputEnabled( true )` is missing |

## 12. Function reference

How to read it: `Name(argument types) -> result types`. `?` after a type means optional, a lone
`?` means the type could not be determined (or that the argument is not used). Where a function
accepts several types only one is listed: `KeyValue` also takes a string as its value, and the
colour setters of `surface` take a `Color` or `r, g, b, a`. The types were read from the C++ code by a script,
so check the C++ source (`game/*/l*.cpp`, `public/l*.cpp`) if a call does not behave as listed.
`Entity`, `Player`, `Weapon` and `Animating` are all entity values. Functions that fill an
argument (`CGameTrace`, or `Vector` in `mathlib.AngleVectors`) need an object you made before:

```lua
local forward, tr = Vector(), trace_t()
mathlib.AngleVectors( ply:EyeAngles(), forward )
local start = ply:Weapon_ShootPosition()
UTIL.TraceLine( start, start + forward * 4096, _E.MASK.SOLID, ply, 0, tr )
if ( tr:DidHit() and IsValid( tr.m_pEnt ) ) then print( tr.m_pEnt:GetClassname(), tr.endpos ) end
```

Trace fields: `m_pEnt`, `startpos`, `endpos`, `normal`, `fraction`, `fractionleftsolid`, `allsolid`,
`startsolid`, `contents`, `surface`, `hitgroup`, `hitbox`, `physicsbone`, `dispFlags`.

Enums are in `_E`: `CONTENTS`, `MASK`, `SURF`, `FCVAR`, `IN` (player buttons) and, on the client,
`FONTFLAG`. Print one with `for k, v in pairs( _E.MASK ) do print( k, v ) end`.

The entity classes nest: a `Player` also has the `CBaseAnimating` (server) and `CBaseEntity`
methods, a `Weapon` the same.

### Lua modules

```text
hook.add(event, name, fn)   hook.remove(event, name)   hook.call(event, gamemode, ...)   hook.gethooks(event?)
concommand.Create(name, fn(ply, cmd, argstring), help, flags)   concommand.Remove(name)
cvar.AddChangeCallback(cvarname, name, fn(var, old, oldnumber))
weapon.get(class)   weapon.getweapons()   weapon.register(table, class, reload)
entity.get(class)   entity.getentities()   entity.register(table, class, reload)
gamemode.get(name)   gamemode.register(table, name, base)   gamemode.call(event, ...)
table.copy(t)   table.hasvalue(t, v)   table.inherit(t, base)   table.merge(t, from)   table.print(t)
ToBaseEntity(ent)   ToPanel(panel)
```

### Global functions

*Server and client:*

```text
AddMultiDamage(CTakeDamageInfo, Entity)
ApplyMultiDamage()
CalculateBulletDamageForce(CTakeDamageInfo, int, Vector, Vector, number?)
CalculateExplosiveDamageForce(CTakeDamageInfo, Vector, Vector, number?)
CalculateMeleeDamageForce(CTakeDamageInfo, Vector, Vector, number?)
ClearMultiDamage()
Color(int, int, int, int?) -> Color
ConCommand(string, string?) -> ConCommand
ConVar(string, string, int?, string?, bool?, number?, bool?, number?) -> ConVar
CTakeDamageInfo(Entity, Entity, number, int, int?, int?, int?, Vector?, Vector?) -> CTakeDamageInfo
GuessDamageForce(CTakeDamageInfo, Vector, Vector, number?)
HTTP() -> bool, string
ImpulseScale(number, number) -> number
include(string)
KeyValues(string, string, int, string, int) -> KeyValues
matrix3x4_t(Vector, Vector, Vector, Vector, number, number, number, number, number, number, number, number) -> matrix3x4_t
print()
QAngle(number?, number?, number?) -> QAngle
ToBasePlayer(Entity) -> Player
ToHL2MPPlayer(Entity?) -> Player
trace_t() -> CGameTrace
type(any) -> string
Vector(number?, number?, number?) -> Vector
VMatrix(matrix3x4_t, Vector, Vector, number, number, number, number, number, number, number, number, number, number, number, number, number) -> VMatrix
```

*Server only:*

```text
CreateEntityByName(string) -> Entity
```

*Client only:*

```text
VGui_GetClientLuaRootPanel() -> Panel
VGui_GetGameUIPanel() -> Panel
```

### Any entity value

*Server and client:*

```text
GetRefTable() -> table
IsValid() -> bool
```

### Entities: `CBaseEntity`

*Server and client:*

```text
BlocksLOS() -> bool
BloodColor() -> int
BoundingRadius() -> number
EmitAmbientSound(Vector, string, int?, number?, number?)
EmitSound(string, number?, Vector, number?) -> number
entindex() -> int
EyeAngles() -> QAngle
EyePosition() -> Vector
GetAbsAngles() -> QAngle
GetAbsOrigin() -> Vector
GetAbsVelocity() -> Vector
GetAnimTime() -> number
GetBaseAnimating() -> Animating
GetBaseEntity() -> Entity
GetBaseVelocity() -> Vector
GetCheckUntouch() -> bool
GetClassname() -> string
GetCollisionGroup() -> int
GetDebugName() -> string
GetDLLType() -> string
GetEffectEntity() -> Entity
GetEffects() -> int
GetEFlags() -> int
GetElasticity() -> number
GetFirstThinkTick() -> int
GetFlags() -> int
GetFollowedEntity() -> Entity
GetGravity() -> number
GetGroundChangeTime() -> number
GetGroundEntity() -> Entity
GetHealth() -> int
GetKeyValue(string) -> bool, string
GetLastThink(string?) -> number
GetLastThinkTick(string) -> int
GetLocalAngles() -> QAngle
GetLocalAngularVelocity() -> QAngle
GetLocalOrigin() -> Vector
GetLocalVelocity() -> Vector
GetMaxHealth() -> int
GetModelIndex() -> int
GetModelName() -> string
GetMoveParent() -> Entity
GetMoveType() -> int
GetOwnerEntity() -> Entity
GetParametersForSound(string?) -> bool, soundparameters
GetPredictionPlayer() -> Player
GetPredictionRandomSeed() -> int
GetSimulatingPlayer() -> Player
GetSimulationTime() -> number
GetSolid() -> int
GetSolidFlags() -> int
GetSoundDuration(string) -> number
GetSoundSourceIndex() -> int
GetTeamNumber() -> int
GetTextureFrameIndex() -> int
GetTouchTrace() -> CGameTrace
GetTracerAttachment() -> int
GetTracerType() -> string
GetVectors() -> Vector, Vector, Vector
GetViewOffset() -> Vector
GetWaterLevel() -> int
GetWaterType() -> int
HasNPCsOnIt() -> bool
InSameTeam(Entity) -> bool
IsAbsQueriesValid() -> bool
IsAIWalkable() -> bool
IsAlive() -> bool
IsAnimatedEveryTick() -> bool
IsBaseObject() -> bool
IsBaseTrain() -> bool
IsBSPModel() -> bool
IsClient() -> bool
IsCurrentlyTouching() -> bool
IsDormant() -> bool
IsEffectActive(int) -> bool
IsEFlagSet(int) -> bool
IsFloating() -> bool
IsFollowingEntity() -> bool
IsInWorld() -> bool
IsMarkedForDeletion() -> bool
IsNPC() -> bool
IsPlayer() -> bool
IsPlayerSimulated() -> bool
IsPointSized() -> bool
IsPrecacheAllowed() -> bool
IsServer() -> bool
IsSimulatedEveryTick() -> bool
IsSimulatingOnAlternateTicks() -> bool
IsSolid() -> bool
IsSolidFlagSet(int) -> bool
IsStandable() -> bool
IsTransparent() -> bool
IsWeapon() -> bool
LocalEyeAngles() -> QAngle
PrecacheScriptSound() -> int
PrecacheSound() -> bool
ShouldCollide(int, int) -> bool
WorldAlignMaxs() -> Vector
WorldAlignMins() -> Vector
WorldAlignSize() -> Vector
WorldSpaceCenter() -> Vector
WorldToEntitySpace(Vector, Vector)
```

*Server only:*

```text
AcceptInput(string, Entity?, Entity?, int, number?) -> bool
Activate()
AddContext(string)
AddEffects(int)
AddEFlags(int)
AddFlag(int)
AddPoints(int, bool)
AddPointsToTeam(int, bool)
AddSolidFlags(int)
AddSpawnFlags(int)
AddTimedOverlay(string, int)
ApplyAbsVelocityImpulse(Vector)
ApplyLocalAngularVelocityImpulse(Vector)
Blocked(Entity)
BodyTarget(Vector, bool?) -> Vector
CanBeHitByMeleeAttack(Entity) -> bool
CanStandOn(Entity) -> bool
ChangeTeam(int)
Classify() -> int
ClassMatches(string) -> bool
ClearEffects()
ClearFlags()
ClearNavIgnore()
ClearSolidFlags()
ClearSpawnFlags()
CollisionRulesChanged()
ComputeAbsDirection(Vector, Vector)
ComputeAbsPosition(Vector, Vector)
ComputeWorldSpaceSurroundingBox(Vector, Vector)
Create(Vector, QAngle, Entity?) -> Entity
CreateNoSpawn(Vector, QAngle, Entity?) -> Entity
DamageDecal(int, int) -> string
DeathNotice(Entity)
DecalTrace(CGameTrace, string)
DecrementTransmitStateOwnedCounter()
DetectInSkybox() -> bool
DispatchResponse(string)
DispatchSpawn() -> int
DispatchTraceAttack(CTakeDamageInfo, Vector, CGameTrace)
DoesHavePlayerChild() -> value
DoImpactEffect(CGameTrace, int) -> value
DrawAbsBoxOverlay()
DrawBBoxOverlay(number)
DrawDebugGeometryOverlays()
DrawDebugTextOverlays() -> int
DrawRBoxOverlay()
DrawTimedOverlays()
DumpResponseCriteria()
EarPosition() -> Vector
EndBlocked()
EndGroundContact(Entity)
EndTouch(Entity)
EntityText(int, string, number, int, int, int, int)
EntityToWorldSpace(Vector, Vector)
Event_Killed(CTakeDamageInfo)
Event_KilledOther(Entity, CTakeDamageInfo)
FireBullets()
FirstMoveChild() -> Entity
FollowEntity(Entity, bool)
FVisible(any, int?) -> bool
GenderExpandString(string) -> string
GetAutoAimCenter() -> Vector
GetAutoAimRadius() -> number
GetDamage() -> number
GetDamageType() -> int
GetDelay() -> number
GetEnemy() -> Entity
GetEntityName() -> string
GetEntitySkybox() -> Entity
GetFriction() -> number
GetGroundVelocityToApply() -> Vector
GetInputDispatchEffectPosition(string) -> Vector, QAngle
GetLocalTime() -> number
GetMoveDoneTime() -> number
GetNextTarget() -> Entity
GetReceivedDamageScale(Entity) -> number
GetSmoothedVelocity() -> Vector
GetSoundEmissionOrigin() -> Vector
GetSpawnFlags() -> int
GetTransmitState() -> int
GetVelocity() -> Vector, Vector
HasSpawnFlags(int) -> bool
HasTarget(string) -> bool
HeadTarget(Vector) -> Vector
ImpactTrace(CGameTrace, int, string?)
IncrementLocalTime(number)
IncrementTransmitStateOwnedCounter()
Instance() -> Entity
Intersects(Entity) -> bool
IsInAnyTeam() -> bool
IsItem() -> bool
IsLockedByMaster() -> bool
IsMoving() -> bool
IsNavIgnored() -> bool
IsNetClient() -> bool
IsTemplate() -> bool
IsTriggered(Entity) -> bool
IsViewable() -> bool
IsWorld() -> bool
KeyValue(string, number) -> bool
MakeDormant()
MoveDone()
NameMatches(string) -> bool
NextMovePeer() -> Entity
ObjectCaps() -> int
OnControls(Entity) -> bool
OnRestore()
OnTakeDamage(CTakeDamageInfo) -> int
PassesDamageFilter(CTakeDamageInfo) -> bool
PhysicsCheckForEntityUntouch()
PhysicsCheckWater() -> bool
PhysicsCheckWaterTransition()
PhysicsImpact(Entity, CGameTrace)
PhysicsMarkEntitiesAsTouching(Entity, CGameTrace)
PhysicsSolidMaskForEntity() -> int
PhysicsSplash(Vector, Vector, number, number) -> bool
PhysicsTouchTriggers()
PostClientActive()
Precache()
PrecacheModel() -> int
PrefetchScriptSound()
PrefetchSound()
RecalcHasPlayerChildBit()
RegisterThinkContext(string) -> int
Remove()
RemoveAllDecals()
RemoveDeferred()
RemoveEffects(int)
RemoveEFlags(int)
RemoveFlag(int)
RemoveSolidFlags(int)
RemoveSpawnFlags(int)
RequiredEdictIndex() -> int
Respawn() -> Entity
SendDebugPivotOverlay()
SetAbsAngles(QAngle)
SetAbsOrigin(Vector)
SetAbsVelocity(Vector)
SetAIWalkable(bool)
SetAllowPrecache()
SetAnimatedEveryTick(bool)
SetAnimTime(number)
SetBaseVelocity(Vector)
SetBlocksLOS(bool)
SetCheckUntouch(bool)
SetClassname(string)
SetCollisionBounds(Vector, Vector)
SetCollisionGroup(int)
SetDamage(int)
SetEffectEntity(Entity)
SetEffects(int)
SetEFlags(int)
SetElasticity(number)
SetFriction(number)
SetGravity(number)
SetGroundChangeTime(number)
SetGroundEntity(Entity)
SetHealth(int)
SetLocalAngles(QAngle)
SetLocalAngularVelocity(QAngle)
SetLocalOrigin(Vector)
SetLocalVelocity(Vector)
SetMaxHealth(int)
SetModel(string) -> bool
SetModelIndex(int)
SetModelName(string)
SetMoveCollide(int)
SetMoveDoneTime(number)
SetMoveType(int, int?)
SetName(string)
SetNavIgnore(number)
SetNextThink(number)
SetOwnerEntity(Entity)
SetParent(Entity, int?)
SetPlayerSimulated(Player)
SetPredictionEligible(bool)
SetRenderColor(number, number, number, number?)
SetRenderColorA(number)
SetRenderColorB(number)
SetRenderColorG(number)
SetRenderColorR(number)
SetShadowCastDistance(number, number)
SetSimulatedEveryTick(bool)
SetSimulationTime(number)
SetSize(Vector, Vector)
SetSolid(int)
SetSolidFlags(int)
SetTextureFrameIndex(int)
SetTransmitState(int) -> int
SetViewOffset(Vector)
SetWaterLevel(int)
SetWaterType(int)
ShouldAttractAutoAim(Entity) -> bool
ShouldSavePhysics() -> bool
ShouldToggle(int, int) -> int
Spawn()
Splash()
StartBlocked(Entity)
StartGroundContact(Entity)
StartTouch(Entity)
StopFollowingEntity()
SUB_AllowedToFade() -> bool
SUB_CallUseToggle()
SUB_DoNothing()
SUB_FadeOut()
SUB_PerformFadeOut()
SUB_Remove()
SUB_StartFadeOut(number?, bool?)
SUB_StartFadeOutInstant()
SUB_Vanish()
TakeDamage(CTakeDamageInfo)
TakeHealth(int, int) -> int
TeamID() -> string
Teleport(Vector, QAngle, Vector)
Think()
ToggleFlag(int)
Touch(Entity)
TraceAttackToTriggers(CTakeDamageInfo, Vector, Vector, Vector)
TraceBleed(number, Vector, CGameTrace, int)
UnsetPlayerSimulated()
UpdateTransmitState() -> int
Use(Entity, Entity, int, number)
ValidateEntityConnections()
VelocityPunch(Vector)
VPhysicsGetObject() -> PhysObj
VPhysicsInitNormal(int, int, bool) -> PhysObj
WakeRestingObjects()
```

*Client only:*

```text
GetFxBlend() -> int
GetObserverCamOrigin() -> Vector
GetRenderAngles() -> QAngle
GetRenderOrigin() -> Vector
HasRecordedThisFrame() -> bool
IsEnabledInToolView() -> bool
IsToolRecording() -> bool
IsTwoPass() -> bool
```

### Animated entities: `CBaseAnimating`

*Server only:*

```text
CalculateIKLocks(number)
ComputeEntitySpaceHitboxSurroundingBox() -> bool, Vector, Vector
ComputeHitboxSurroundingBox() -> bool, Vector, Vector
DoMuzzleFlash()
FindBodygroupByName(string) -> int
FindTransitionSequence(int, int) -> int
GetAnimTimeInterval() -> number
GetAttachment(int, Vector, QAngle) -> bool
GetAttachmentLocal(int, Vector, QAngle) -> bool
GetBaseAnimating() -> Animating
GetBodygroup(int) -> int
GetBodygroupCount(int) -> int
GetBodygroupName(int) -> string
GetBonePosition(int|string) -> Vector, QAngle
GetCycle() -> number
GetFlexDescFacs(int|string) -> string
GetHitboxSet() -> int
GetHitboxSetCount() -> int
GetHitboxSetName() -> string
GetNumBodyGroups() -> int
GetNumFlexControllers() -> int
GetPlaybackRate() -> number
GetPoseParameter(int|string) -> number
GetPoseParameterRange(int|string) -> bool, number, number
GetSequence() -> int
GetSequenceActivity(int|string) -> int
GetSequenceActivityName(int|string) -> string
GetSequenceGroundSpeed(int|string) -> number
GetSequenceLinearMotion(int|string) -> Vector
GetSequenceName(int|string) -> string
InvalidateBoneCache()
InvalidateMdlCache()
IsActivityFinished() -> bool
IsOnFire() -> bool
IsRagdoll() -> bool
IsSequenceFinished() -> bool
IsSequenceLooping(int|string) -> bool
LookupActivity(string) -> int
LookupAttachment(string) -> int
LookupBone(string) -> int
LookupPoseParameter(string) -> int
LookupSequence(string) -> int
ResetSequence(int|string)
ResetSequenceInfo()
SelectWeightedSequence(int) -> int
SequenceDuration(int) -> number
SequenceLoops() -> bool
SetBoneController(int, number) -> number
SetCycle(number)
SetHitboxSet(int)
SetHitboxSetByName(string)
SetPlaybackRate(number)
SetPoseParameter(int|string, number) -> number
SetSequence(int|string)
StudioFrameAdvance()
TransferDissolveFrom(Animating)
UseClientSideAnimation()
```

### Players: `CBasePlayer`

*Server and client:*

```text
EyeAngles() -> QAngle
EyePosition() -> Vector
EyePositionAndVectors(Vector, Vector, Vector, Vector)
EyeVectors(Vector, Vector?, Vector?)
GetActiveWeapon() -> Weapon
GetAmmoCount(int) -> int
GetAutoaimVector(number) -> Vector
GetBonusChallenge() -> int
GetBonusProgress() -> int
GetDeathTime() -> number
GetDefaultFOV() -> int
GetFOV() -> number
GetFOVDistanceAdjustFactor() -> number
GetFOVTime() -> number
GetHealth() -> int
GetImpulse() -> int
GetLaggedMovementValue() -> number
GetLastKnownPlaceName() -> string
GetNextAttack() -> number
GetObserverMode() -> int
GetObserverTarget() -> Entity
GetOffset_m_Local() -> int
GetPlayerLocalData() -> int/number/bool
GetPlayerMaxs() -> Vector
GetPlayerMins() -> Vector
GetPlayerName() -> string
GetPreviouslyPredictedOrigin() -> Vector
GetPunchAngle() -> QAngle
GetStepSoundVelocities() -> number, number
GetSwimSoundTime() -> number
GetTimeBase() -> number
GetTracerType() -> string
GetUseEntity() -> Entity
GetUserID() -> int
GetViewModel(int) -> Animating
GetWaterJumpTime() -> number
GetWeapon(int) -> Weapon
IsBot() -> bool
IsHLTV() -> bool
IsInAVehicle() -> bool
IsObserver() -> bool
IsPlayer() -> bool
IsPlayerUnderwater() -> bool
IsSuitEquipped() -> bool
IsUseableEntity(Entity, int) -> bool
LocalEyeAngles() -> QAngle
Weapon_ShootPosition() -> Vector
```

*Server only:*

```text
AbortReload()
AddToPlayerSimulationList(Entity)
BodyAngles() -> QAngle
BodyTarget(Vector, bool) -> Vector
BumpWeapon(Weapon) -> bool
CheckObserverSettings()
CheckTrainUpdate()
Classify() -> int
ClearZoomOwner()
CreateCorpse()
CreateViewModel(int)
CurrentCommandNumber() -> int
DamageEffect(number, int)
DeathSound(CTakeDamageInfo)
DestroyViewModels()
DoMuzzleFlash()
DrawDebugGeometryOverlays()
Duck()
EnableControl(bool)
EntSelectSpawnPoint() -> Entity
EquipSuit(bool?)
Event_Dying()
Event_Killed(CTakeDamageInfo)
Event_KilledOther(Entity, CTakeDamageInfo)
ExitLadder()
FindNextObserverTarget(bool) -> Entity
FindUseEntity() -> Entity
FlashlightIsOn() -> int
FlashlightTurnOff()
FlashlightTurnOn()
ForceObserverMode(int)
ForceRespawn()
ForceSimulation()
GetClientIndex() -> int
GetDelayTicks() -> int
GetNetworkIDString() -> string
GetNextObserverSearchStartPoint(bool) -> int
GetReplayEntity() -> int
GetVehicleAnalogControlBias() -> int
GetVehicleEntity() -> Entity
GiveAmmo(int, int, bool?) -> int
GiveNamedItem(string, int?) -> Entity
HasAnyAmmoOfType(int) -> bool
HasNamedPlayerItem(string) -> Entity
HasPhysicsFlag(int) -> bool
HasWeapons() -> bool
HideViewModels()
HintMessage(string)
ImpulseCommands()
InitHUD()
InitialSpawn()
IsDead() -> bool
IsFakeClient() -> bool
IsIlluminatedByFlashlight(Entity) -> bool, number
IsNetClient() -> bool
IsOnLadder() -> bool
IsSinglePlayerGameEnding() -> bool
IsValidObserverTarget(Entity) -> bool
ItemPostFrame()
ItemPreFrame()
Jump()
JumptoPosition(Vector, QAngle)
LeaveVehicle()
LockPlayerInPlace()
MaxSpeed() -> number
ModeWantsSpectatorGUI(int) -> bool
MyCombatCharacterPointer() -> Player
NotifySinglePlayerGameEnding()
OnRestore()
OnTakeDamage_Alive(CTakeDamageInfo) -> int
OnVehicleStart()
PackDeadPlayerItems()
PauseBonusProgress(bool?)
PhysicsSimulate()
PhysicsSolidMaskForEntity() -> int
PlayerDeathThink()
PlayerUse()
PostThink()
PreThink()
RemoveAllAmmo()
RemoveAllItems(bool)
RemoveAmmo(int, int)
RemoveFromPlayerSimulationList(Entity)
RemovePlayerItem(Weapon) -> bool
RemoveSuit()
RequiredEdictIndex() -> int
ResetAutoaim()
ResetObserverMode()
RumbleEffect(int, int, int)
SelectItem(string, int?)
SelectLastItem()
SetAmmoCount(int, int)
SetAnimation(int)
SetAnimationExtension(string)
SetBloodColor(int)
SetBodyPitch(number)
SetBonusChallenge(int)
SetBonusProgress(int)
SetFlashlightEnabled(bool)
SetFOV(Entity, int, number, int?) -> bool
SetLadderNormal(Vector)
SetMaxSpeed(number)
SetNextAttack(number)
SetPlayerLocalData(string, int)
SetPlayerName(string)
SetPlayerUnderwater(bool)
SetPreviouslyPredictedOrigin(Vector)
SetPunchAngle(QAngle)
SetSuitUpdate(string, int, int)
SetSwimSoundTime(number)
SetVehicleAnalogControlBias(int)
SetWaterJumpTime(number)
SetWeaponAnimType(string)
SharedSpawn()
ShouldFadeOnDeath() -> bool
ShouldShowHints() -> bool
ShowCrosshair(bool)
ShowViewModel(bool)
SimulatePlayerSimulatedEntities()
SmoothViewOnStairs(Vector)
SnapEyeAngles(QAngle)
Spawn()
StartObserverMode(int) -> bool
StopObserverMode()
StopReplayMode()
SwitchToNextBestWeapon(Weapon) -> bool
TakeHealth(number, int) -> int
UnlockPlayer()
UpdateClientData()
UpdatePlayerSound()
UpdateTransmitState()
UpdateUnderwaterState()
UsingStandardWeaponsInVehicle() -> bool
ValidateCurrentObserverTarget()
ViewPunch(QAngle)
ViewPunchReset(number?)
Weapon_CanSwitchTo(Weapon) -> bool
Weapon_CanUse(Weapon) -> bool
Weapon_Drop(Weapon, Vector?, Vector?)
Weapon_DropSlot(int)
Weapon_Equip(Weapon)
Weapon_GetLast() -> Weapon
Weapon_OwnsThisType(string, int?) -> Weapon
Weapon_SetLast(Weapon)
Weapon_ShouldSelectItem(Weapon) -> bool
Weapon_ShouldSetLast(Weapon, Weapon) -> bool
Weapon_Switch(Weapon, int?) -> bool
WeaponCount() -> int
```

*Client only:*

```text
GetLocalPlayer() -> Player
```

### Players: `CHL2MP_Player`

*Server and client:*

```text
CalcView() -> Vector, QAngle, number, number, number
```

*Server only:*

```text
BecomeRagdollOnClient(Vector) -> Animating/bool
CalculateIKLocks(number)
CanSprint() -> bool
DoAnimationEvent(int)
GetPlayerModelType() -> int
```

### Weapons: `CBaseCombatWeapon`

*Server and client:*

```text
GetActivity() -> int
GetAnimPrefix() -> string
GetBulletType() -> int
GetDamage(number, int) -> number
GetDeathNoticeName() -> string
GetDefaultAnimSpeed() -> number
GetDefaultClip1() -> int
GetDefaultClip2() -> int
GetDrawActivity() -> int
GetFireRate() -> number
GetIdealActivity() -> int
GetIdealSequence() -> int
GetMaxAutoAimDeflection() -> number
GetMaxBurst() -> int
GetMaxClip1() -> int
GetMaxClip2() -> int
GetMaxRestTime() -> number
GetMinBurst() -> int
GetMinRestTime() -> number
GetName() -> string
GetOwner() -> Player
GetPosition() -> int
GetPrimaryAmmoCount() -> int
GetPrimaryAmmoType() -> int
GetPrimaryAttackActivity() -> int
GetPrintName() -> string
GetRandomBurst() -> int
GetRumbleEffect() -> int
GetSecondaryAmmoCount() -> int
GetSecondaryAmmoType() -> int
GetSecondaryAttackActivity() -> int
GetShootSound(int) -> string
GetSlot() -> int
GetSubType() -> int
GetViewModel(int?) -> string
GetViewModelSequenceDuration() -> number
GetWeaponFlags() -> int
GetWeaponIdleTime() -> number
GetWeight() -> int
GetWorldModel() -> string
GetWpnData() -> string/bool/int
HasAmmo() -> bool
HasPrimaryAmmo() -> bool
HasSecondaryAmmo() -> bool
HasWeaponIdleTimeElapsed() -> bool
IsAllowedToSwitch() -> bool
IsLocked(Entity) -> bool
IsMeleeWeapon() -> bool
IsPredicted() -> bool
IsViewModelSequenceFinished() -> bool
IsWeaponVisible() -> bool
IsWeaponZoomed() -> bool
```

*Server only:*

```text
AbortReload()
Activate()
ActivityListCount() -> int
ActivityOverride(int) -> int, bool
AddViewKick()
AllowsAutoSwitchFrom() -> bool
AllowsAutoSwitchTo() -> bool
CalcViewmodelBob() -> number
CanBePickedUpByNPCs() -> bool
CanBeSelected() -> bool
CanDeploy() -> bool
CanHolster() -> bool
CanLower() -> bool
CheckReload()
Clip1() -> int
Clip2() -> int
DefaultDeploy(string, string, int, string) -> bool
DefaultReload(int, int, int) -> bool
DefaultTouch(Entity)
Deploy() -> bool
DisplayAltFireHudHint()
DisplayReloadHudHint()
Drop(Vector)
FinishReload()
GiveDefaultAmmo()
HandleFireOnEmpty()
HideThink()
ItemBusyFrame()
ItemHolsterFrame()
ItemPostFrame()
ItemPreFrame()
Lock(number, Entity)
Lower() -> bool
MaintainIdealActivity()
OnActiveStateChanged(int)
OnRestore()
Precache()
PrimaryAttack()
Ready() -> bool
Reload() -> bool
ReloadOrSwitchWeapons() -> bool
RescindAltFireHudHint()
RescindReloadHudHint()
SecondaryAttack()
SendViewModelAnim(int)
SendWeaponAnim(int) -> bool
SetActivity(int)
SetIdealActivity(int) -> bool
SetPickupTouch()
SetPrimaryAmmoCount(int)
SetSecondaryAmmoCount(int)
SetSubType(int)
SetViewModel()
SetViewModelIndex(int?)
SetWeaponIdleTime(number)
SetWeaponVisible(bool)
ShouldDisplayAltFireHUDHint() -> bool
ShouldDisplayReloadHUDHint() -> bool
ShouldShowControlPanels() -> bool
Spawn()
StartSprinting() -> bool
StopSprinting() -> bool
StopWeaponSound(int)
UsesClipsForAmmo1() -> bool
UsesClipsForAmmo2() -> bool
UsesPrimaryAmmo() -> bool
UsesSecondaryAmmo() -> bool
VisibleInWeaponSelection() -> bool
WeaponAutoAimScale() -> number
WeaponIdle()
WeaponSound(int, number?)
WeaponState() -> int
```

### Physics objects

*Server only:*

```text
ApplyForceCenter(Vector)
EnableGravity(bool)
EnableMotion(bool)
GetMass() -> number
GetVelocity() -> Vector
IsGravityEnabled() -> bool
IsMotionEnabled() -> bool
SetMass(number)
SetVelocity(Vector)
Sleep()
Wake()
```

### Damage: `CTakeDamageInfo`

*Server and client:*

```text
AddDamage(number)
AddDamageType(int)
AdjustPlayerDamageInflictedForSkillLevel()
AdjustPlayerDamageTakenForSkillLevel()
BaseDamageIsValid() -> bool
CopyDamageToBaseDamage()
DebugGetDamageTypeString(int) -> string
GetAmmoName() -> string
GetAmmoType() -> int
GetAttacker() -> Entity
GetBaseDamage() -> number
GetDamage() -> number
GetDamageCustom() -> int
GetDamageForce() -> Vector
GetDamagePosition() -> Vector
GetDamageStats() -> int
GetDamageType() -> int
GetInflictor() -> Entity
GetMaxDamage() -> number
GetReportedPosition() -> Vector
GetWeapon() -> Entity
ScaleDamage(number)
ScaleDamageForce(number)
SetAmmoType(int)
SetAttacker(Entity)
SetDamage(number)
SetDamageCustom(int)
SetDamageForce(Vector)
SetDamagePosition(Vector)
SetDamageStats(int)
SetDamageType(int)
SetInflictor(Entity)
SetMaxDamage(number)
SetReportedPosition(Vector)
SetWeapon(Entity)
SubtractDamage(number)
```

### Traces: `CGameTrace`

*Server and client:*

```text
DidHit() -> bool
DidHitNonWorldEntity() -> bool
DidHitWorld() -> bool
GetEntityIndex() -> int
IsDispSurface() -> bool
IsDispSurfaceBuildable() -> bool
IsDispSurfaceProp1() -> bool
IsDispSurfaceProp2() -> bool
IsDispSurfaceWalkable() -> bool
```

### `gEntList`

*Server only:*

```text
CleanupDeleteList()
Clear()
FindEntityByClassname(Entity?, string) -> Entity
FindEntityByClassnameNearest(string, Vector, number) -> Entity
FindEntityByClassnameWithin(Entity?, string, Vector, number) -> Entity
FindEntityByModel(Entity?, string) -> Entity
FindEntityByName(Entity?, string, Entity?, Entity?, Entity?) -> Entity
FindEntityByNameNearest(string, Vector, number, Entity?, Entity?, Entity?) -> Entity
FindEntityByNameWithin(Entity?, string, Vector, number, Entity?, Entity?, Entity?) -> Entity
FindEntityByTarget(Entity?, string) -> Entity
FindEntityClassNearestFacing(Vector, Vector, number, string) -> Entity
FindEntityGeneric(Entity?, string, Entity?, Entity?, Entity?) -> Entity
FindEntityGenericNearest(string, Vector, number, Entity?, Entity?, Entity?) -> Entity
FindEntityGenericWithin(Entity?, string, Vector, number, Entity?, Entity?, Entity?) -> Entity
FindEntityInSphere(Entity?, Vector, number) -> Entity
FindEntityNearestFacing(Vector, Vector, number) -> Entity
FindEntityProcedural(string, Entity?, Entity?, Entity?) -> Entity
FirstEnt() -> Entity
IsClearingEntities() -> bool
NextEnt(Entity?) -> Entity
NotifyCreateEntity(Entity)
NotifySpawn(Entity)
NumberOfEdicts() -> int
NumberOfEntities() -> int
ResetDeleteList() -> int
```

### `UTIL`

*Server and client:*

```text
EntityHasMatchingRootParent(Entity, Entity) -> bool
IsLowViolence() -> bool
IsSpaceEmpty(Entity, Vector, Vector) -> bool
PlayerByIndex(int) -> Player
PointContents(Vector) -> int
SharedRandomAngle(string, number, number, int?) -> QAngle
SharedRandomFloat(string, number, number, int?) -> number
SharedRandomInt(string, int, int, int?) -> int
SharedRandomVector(string, number, number, int?) -> Vector
ShouldShowBlood(int) -> bool
TraceEntity(Entity, Vector, Vector, int, Entity?, int, CGameTrace)
TraceHull(Vector, Vector, Vector, Vector, int, Entity, int, CGameTrace)
TraceLine(Vector, Vector, int, Entity?, int, CGameTrace)
TraceModel(Vector, Vector, Vector, Vector, Entity, int, CGameTrace)
Tracer(Vector, Vector, int?, int?, number?, bool?, string?, int?)
VecToPitch(Vector) -> number
VecToYaw(Vector) -> number
YawToVector(number) -> Vector
```

*Server only:*

```text
AxisStringToPointDir(string) -> Vector, Vector
AxisStringToPointPoint(string) -> Vector, Vector
AxisStringToUnitDir(string) -> Vector
Beam(Vector, Vector, int, int, int, int, number, number, number, int, number, int, int, int, number)
BloodDecalTrace(CGameTrace, int)
BloodDrips(Vector, Vector, int, int)
BloodImpact(Vector, Vector, int, int)
BloodSpray(Vector, Vector, int, int)
BloodStream(Vector, Vector, int, int)
Bubbles(Vector, Vector, int)
BubbleTrail(Vector, Vector, int)
CanCreateEntityClass(string) -> bool
ClearTrace(CGameTrace)
ClientPrint(Player, int, string, string?, string?, string?, string?)
ClientPrintAll(int, string, string?, string?, string?, string?)
ClientPVSIsExpanded() -> bool
ClipPunchAngleOffset(QAngle, Player, QAngle)
DecalTrace(CGameTrace, string)
DropToFloor(Entity, int, Entity?) -> int
EmitAmbientSound(int, Vector, string, number, int, int, int, number?) -> number
ENTINDEX(Entity) -> int
EntitiesInBox(int, Vector, Vector, int) -> int, Entity
EntitiesInSphere(int, Vector, number, int) -> int, Entity
EntityByIndex(int) -> Entity
EntityInSolid(Entity) -> int
FindClientInPVS(Vector, Vector) -> Entity
FindWaterSurface(Vector, number, number) -> number
FNullEnt(Entity) -> bool
FStrEq(string, string) -> bool
GetCommandClient() -> Player
GetCommandClientIndex() -> int
GetListenServerHost() -> Player
GetLocalPlayer() -> Player
GetPlayerConnectionInfo(int) -> int, int
GetSimulationInterval() -> number
ImpactTrace(CGameTrace, int, string?)
INDEXENT(int) -> Entity
IsCommandIssuedByServerAdmin() -> bool
IsValidEntity(Entity) -> bool
MuzzleFlash(Vector, QAngle, int, int)
ParticleTracer(string, Vector, Vector, int?, int?, bool?)
PlayerByName(string) -> Player
PlayerByUserId(int) -> Player
PlayerDecalTrace(CGameTrace, int)
PointAtEntity(Entity, Entity) -> bool
PointOnLineNearestPoint(Vector, Vector, Vector, bool?) -> Vector
PrecacheDecal(string, bool?) -> int
PrecacheOther(string, string?)
PredictedPosition(Entity, number) -> Vector
RandomBloodVector() -> Vector
Remove(Entity)
SayText(string, Player)
SayTextAll(string, Player?, bool?)
ScreenShake(Vector, number, number, number, number, int, bool?)
ScreenShakeObject(Entity, Vector, number, number, number, number, int, bool?)
SetOrigin(Entity, Vector, bool?)
SetSize(Entity, Vector, Vector)
ShowMessage(string, Player)
ShowMessageAll(string)
Smoke(Vector, number, number)
SnapDirectionToAxis(Vector, number?)
TeamsMatch(string, string) -> bool
TransferPoseParameters(Entity, Entity) -> bool
ViewPunch(Vector, QAngle, number, bool)
WaterLevel(Vector, number, number) -> number
```

*Client only:*

```text
ComputeStringWidth(HFont, string) -> int
ScreenHeight() -> int
ScreenWidth() -> int
```

### `engine`

*Server and client:*

```text
GetAppID() -> int
IsLowViolence() -> bool
IsPaused() -> bool
Time() -> number
```

*Server only:*

```text
AllowImmediateEdictReuse()
ChangeLevel(string, string?)
ChangeTeam(string)
CopyFile(string, string) -> bool
CreateFakeClient(string) -> Entity
ForceExactFile(string)
ForceSimpleMaterial(string)
GetClientConVarValue(int, string) -> string
GetEntityCount() -> int
GetGameDir() -> string
GetMapEntitiesString() -> string
GetMostRecentlyLoadedFileName() -> string
GetSaveFileName() -> string
IndexOfEdict(Entity) -> int
InsertServerCommand(string)
IsDecalPrecached(string) -> bool
IsDedicatedServer() -> bool
IsGenericPrecached(string) -> bool
IsInCommentaryMode() -> int
IsInEditMode() -> int
IsInternalBuild() -> bool
IsMapValid(string) -> int
IsModelPrecached(string) -> bool
LockNetworkStringTables(bool) -> bool
LogPrint(string)
MultiplayerEndGame()
PrecacheDecal(string, bool) -> int
PrecacheGeneric(string, bool) -> int
PrecacheModel(string, bool) -> int
PrecacheSentenceFile(string, bool) -> int
SentenceGroupIndexFromName(string) -> int
SentenceGroupNameFromIndex(int) -> string
SentenceIndexFromName(string) -> int
SentenceLength(int) -> number
SentenceNameFromIndex(int) -> string
ServerCommand(string)
ServerExecute()
SetDedicatedServerBenchmarkMode(bool)
```

*Client only:*

```text
Con_IsVisible() -> bool
GetDXSupportLevel() -> int
GetEngineBuildNumber() -> int
GetGameDirectory() -> string
GetLastTimeStamp() -> number
GetLevelName() -> string
GetLightForPoint(Vector, bool) -> Vector
GetLightForPointFast(Vector, bool) -> Vector
GetLocalPlayer() -> int
GetMaxClients() -> int
GetPlayerForUserID(int) -> int
GetPlayerInfo(int) -> bool, bool
GetProductVersionString() -> string
GetScreenAspectRatio() -> number
GetScreenSize() -> int, int
IsConnected() -> bool
IsDrawingLoadingImage() -> bool
IsHLTV() -> bool
IsInGame() -> bool
IsLevelMainMenuBackground() -> bool
IsPlayingDemo() -> bool
IsPlayingTimeDemo() -> bool
IsRecordingDemo() -> bool
IsSkyboxVisibleFromPoint(Vector) -> int
IsTakingScreenshot() -> bool
Key_LookupBinding(string) -> string
MapHasHDRLighting() -> bool
RequestSandbox(string, ...)
SupportsHDR() -> bool
```

### `gpGlobals`

*Server and client:*

```text
absoluteframetime() -> number
curtime() -> number
framecount() -> int
frametime() -> number
interval_per_tick() -> number
IsClient() -> bool
maxClients() -> int
network_protocol() -> int
realtime() -> number
simTicksThisFrame() -> int
tickcount() -> int
```

### `random`

*Server and client:*

```text
RandomFloat(number?, number?) -> number
RandomFloatExp(number?, number?, number?) -> number
RandomInt(int, int) -> int
SetSeed(int)
```

### `mathlib`

*Server and client:*

```text
AngleVectors(QAngle, Vector, Vector, Vector)
clamp(number, number, number) -> number
VectorAngles(Vector, Vector, QAngle)
```

### `Vector`

*Server and client:*

```text
Cross(Vector) -> Vector
DistTo(Vector) -> number
DistToSqr(Vector) -> number
Dot(Vector) -> number
Init(number?, number?, number?)
Invalidate()
IsLengthGreaterThan(number) -> bool
IsLengthLessThan(number) -> bool
IsValid() -> bool
Length() -> number
Length2D() -> number
Length2DSqr() -> number
LengthSqr() -> number
Max(Vector) -> Vector
Min(Vector) -> Vector
MulAdd(Vector, Vector, number)
Negate()
NormalizeInPlace() -> number
Random(number, number)
WithinAABox(Vector, Vector) -> bool
Zero()
```

### `QAngle`

*Server and client:*

```text
Init(number?, number?, number?)
Invalidate()
IsValid() -> bool
Length() -> number
LengthSqr() -> number
```

### `Color`

*Server and client:*

```text
a() -> int
b() -> int
g() -> int
GetColor() -> int, int, int, int
GetRawColor() -> int
r() -> int
SetColor(int, int, int, int?)
SetRawColor(int)
```

### `VMatrix`

*Server and client:*

```text
ApplyRotation(Vector) -> Vector
As3x4() -> matrix3x4_t
Base() -> number
CopyFrom3x4(matrix3x4_t)
GetBasisVectors(Vector, Vector, Vector)
GetForward() -> Vector
GetLeft() -> Vector
GetScale() -> Vector
GetTranslation() -> Vector
GetUp() -> Vector
Identity()
Init(matrix3x4_t, number, number, number, number, number, number, number, number, number, number, number, number, number, number, number)
InverseGeneral(VMatrix) -> bool
InverseTR() -> VMatrix
IsIdentity() -> bool
IsRotationMatrix() -> bool
MatrixMul(VMatrix, VMatrix)
NormalizeBasisVectors() -> VMatrix
PostTranslate(Vector)
PreTranslate(Vector)
Scale(Vector) -> VMatrix
Set3x4(matrix3x4_t)
SetBasisVectors(Vector, Vector, Vector)
SetForward(Vector)
SetLeft(Vector)
SetTranslation(Vector)
SetUp(Vector)
SetupMatrixOrgAngles(Vector, QAngle)
Transpose() -> VMatrix
Transpose3x3() -> VMatrix
V3Mul(Vector, Vector)
VMul3x3(Vector) -> Vector
VMul3x3Transpose(Vector) -> Vector
VMul4x3(Vector) -> Vector
VMul4x3Transpose(Vector) -> Vector
```

### `matrix3x4_t`

*Server and client:*

```text
Base() -> number
Init(Vector, Vector, Vector, Vector)
Invalidate()
```

### `cvar`

*Server and client:*

```text
ConsoleColorPrintf(Color, string)
ConsoleDPrintf(string)
ConsolePrintf(string)
FindVar(string) -> ConVar
```

*Server only:*

```text
AllocateDLLIdentifier() -> int
GetCommandLineValue(string) -> string
RevertFlaggedConVars(int)
```

### `ConVar`

*Server and client:*

```text
AddFlags(int)
GetBool() -> bool
GetDefault() -> string
GetFloat() -> number
GetHelpText() -> string
GetInt() -> int
GetMax() -> bool, number
GetMin() -> bool, number
GetName() -> string
GetString() -> string
IsCommand() -> bool
IsFlagSet(int) -> bool
IsRegistered() -> bool
Revert()
SetValue(string)
```

### `ConCommand`

*Server and client:*

```text
CanAutoComplete() -> bool
IsCommand() -> bool
```

### `dbg`

*Server and client:*

```text
ConColorMsg(Color, string)
ConDColorMsg(Color, string)
ConDLog(string)
ConDMsg(string)
ConDWarning(string)
ConLog(string)
ConMsg(string)
ConWarning(string)
DevLog(string)
DevMsg(string)
DevWarning(string)
DLog(string, int, string)
DMsg(string, int, string)
DWarning(string, int, string)
IsSpewActive(string, int) -> bool
Log(string)
Msg(string)
NetLog(int, string)
NetMsg(int, string)
NetWarning(int, string)
Warning(string)
```

*Server only:*

```text
Error(string)
SpewActivate(string, int)
```

### `filesystem`

*Server only:*

```text
AddSearchPath(string, string, int?)
Close(FileHandle)
CreateDirHierarchy(string, string?)
EndOfFile(FileHandle) -> bool
FileExists(string, string?) -> bool
Flush(FileHandle)
GetLocalCopy(string)
IsDirectory(string, string?) -> bool
IsFileImmediatelyAvailable(string) -> bool
IsFileWritable(string, string?) -> bool
IsOk(FileHandle) -> bool
IsSteam() -> bool
Open(string, string, string?) -> FileHandle
Precache(string, string?) -> bool
PrintOpenedFiles()
PrintSearchPaths()
Read(int, FileHandle) -> int, string
RemoveFile(string, string?)
RemoveSearchPath(string, string?) -> bool
RenameFile(string, string, string?) -> bool
SetFileWritable(string, bool, string?) -> bool
SetWarningLevel(int)
Size(string, string?) -> int
Write(string, FileHandle) -> int
```

### `KeyValues`

*Server and client:*

```text
AddSubKey(KeyValues)
Clear()
CopySubkeys(KeyValues)
CreateNewKey() -> KeyValues
deleteThis()
FindKey(int, bool?) -> KeyValues
GetColor(int) -> Color
GetDataType(string?) -> int
GetFirstSubKey() -> KeyValues
GetFirstTrueSubKey() -> KeyValues
GetFirstValue() -> KeyValues
GetFloat(int, number?) -> number
GetInt(int, int?) -> int
GetName() -> string
GetNameSymbol() -> int
GetNextKey() -> KeyValues
GetNextTrueSubKey() -> KeyValues
GetNextValue() -> KeyValues
GetString(int, string?) -> string
IsEmpty(int) -> bool
LoadFromFile(string, string?) -> bool
MakeCopy() -> KeyValues
RemoveSubKey(KeyValues)
SetColor(string, Color)
SetFloat(string, number)
SetInt(string, int)
SetName(string)
SetString(string, string)
SetStringValue(string)
UsesEscapeSequences(bool)
```

*Server only:*

```text
SaveToFile(string, string?) -> bool
```

### Recipient filters

*Server and client:*

```text
AddAllPlayers()
AddRecipient(Player)
AddRecipientsByPAS(Vector)
GetRecipientCount() -> int
GetRecipientIndex(int) -> int
IsReliable() -> bool
MakeReliable()
RemoveAllRecipients()
UsePredictionRules()
```

*Server only:*

```text
RemoveRecipient(Player)
```

### `networkstringtable`

*Server only:*

```text
FindTable(string) -> INetworkStringTable
GetNumTables() -> int
GetTable(int) -> INetworkStringTable
```

### `INetworkStringTable`

*Server only:*

```text
ChangedSinceTick(int) -> bool
FindStringIndex(string) -> int
GetEntryBits() -> int
GetMaxStrings() -> int
GetNumStrings() -> int
GetString(int) -> string
GetTableId() -> int
GetTableName() -> string
```

### `surface`

*Client only:*

```text
AddBitmapFontFile(string) -> bool
AddCustomFontFile(string, string) -> bool
CreateFont() -> HFont
CreateNewTextureID(bool?) -> int
DrawFilledRect(int, int, int, int)
DrawFilledRectFade(int, int, int, int, int, int, bool)
DrawFlushText()
DrawGetAlphaMultiplier() -> number
DrawGetTextPos() -> int, int
DrawGetTextureId(string) -> int
DrawGetTextureSize(int) -> int, int
DrawLine(int, int, int, int)
DrawOutlinedCircle(int, int, int, int)
DrawOutlinedRect(int, int, int, int)
DrawPrintText(string, ?, int?)
DrawSetAlphaMultiplier(number)
DrawSetColor(Color, int, int, int)
DrawSetTextColor(Color, int, int, int)
DrawSetTextFont(HFont)
DrawSetTextPos(int, int)
DrawSetTextScale(number, number)
DrawSetTexture(int)
DrawSetTextureFile(int, string, int, bool)
DrawTexturedRect(int, int, int, int)
DrawTexturedSubRect(int, int, int, int, number, number, number, number)
GetBitmapFontName(string) -> string
GetCharABCwide(HFont, int) -> int, int
GetCharacterWidth(HFont, int) -> int
GetFontAscent(HFont, string) -> int
GetFontTall(HFont) -> int
GetProportionalBase() -> int, int
GetResolutionKey() -> string
GetScreenSize() -> int, int
GetTextSize(HFont, string) -> int, int
GetWorkspaceBounds() -> int, int
IsCursorVisible() -> bool
IsFontAdditive(HFont) -> bool
IsTextureIDValid(int) -> bool
PlaySound(string)
SetFontGlyphSet(HFont, string, int, int, int, int, int, int?, int?) -> bool
SurfaceGetCursorPos() -> int, int
```

### `input`

*Client only:*

```text
GetCursorPos() -> int, int
GetCursorPosition() -> int, int
GetFocus() -> Panel
GetMouseOver() -> Panel
IsKeyDown(int) -> bool
IsMouseDown(int) -> bool
SetCursorPos(int, int)
WasKeyPressed(int) -> bool
WasKeyReleased(int) -> bool
WasKeyTyped(int) -> bool
WasMouseDoublePressed(int) -> bool
WasMousePressed(int) -> bool
WasMouseReleased(int) -> bool
```

### `scheme`

*Client only:*

```text
GetDefaultScheme() -> HScheme
GetIScheme(HScheme) -> IScheme
GetProportionalNormalizedValue(int) -> int
GetProportionalNormalizedValueEx(HScheme, int) -> int
GetProportionalScaledValue(int) -> int
GetProportionalScaledValueEx(HScheme, int) -> int
GetScheme(string) -> HScheme
LoadSchemeFromFile(string, string) -> HScheme
```

### `IScheme`

*Client only:*

```text
GetColor(string, Color) -> Color
GetFont(string, bool?) -> HFont
GetFontName(HFont) -> string
GetResourceString(string) -> string
```

### `enginevgui`

*Client only:*

```text
GetPanel(int) -> Panel
IsGameUIVisible() -> bool
```

### `vgui`

*Client only:*

```text
Button(Panel?, string, string, Panel, string?) -> Panel
CheckButton(Panel?, string?, string?) -> Panel
Frame(Panel?, string?, bool?) -> Panel
Panel(Panel?, string?) -> Panel
PropertyDialog(Panel?, string) -> Panel
PropertyPage(Panel?, string) -> Panel
RichText(Panel?, string?) -> Panel
TextEntry(Panel?, string?) -> Panel
```

### `Panel`

*Client only:*

```text
AddActionSignalTarget(Panel)
DeletePanel()
DisableMouseInputForThisPanel(bool)
DrawBox(int, int, int, int, Color, number, bool?)
DrawHollowBox(int, int, int, int, Color, number)
FindChildByName(string, bool?) -> Panel
FindChildIndexByName(string) -> int
FindSiblingByName(string) -> Panel
GetAlpha() -> int
GetBgColor() -> Color
GetBounds() -> int, int
GetChild(int) -> Panel
GetChildCount() -> int
GetClassName() -> string
GetClipRect() -> int, int
GetDescription() -> string
GetFgColor() -> Color
GetInset() -> int, int
GetMinimumSize() -> int, int
GetModuleName() -> string
GetName() -> string
GetPaintSize() -> int, int
GetPanelBaseClassName() -> string
GetPanelClassName() -> string
GetParent() -> Panel
GetPos() -> int, int
GetRefTable() -> table
GetSize() -> int, int
GetTabPosition() -> int
GetTall() -> int
GetVPanel() -> Panel
GetVParent() -> Panel
GetWide() -> int
GetZPos() -> int
HasFocus() -> bool
InvalidateLayout(bool?, bool?)
IsAutoDeleteSet() -> bool
IsCursorOver() -> bool
IsEnabled() -> bool
IsKeyBoardInputEnabled() -> bool
IsLayoutInvalid() -> bool
IsMouseInputEnabled() -> bool
IsOpaque() -> bool
IsPopup() -> bool
IsProportional() -> bool
IsVisible() -> bool
IsWithin(int, int) -> bool
LocalToScreen(int, int) -> int, int
MakePopup(bool?, bool?)
MakeReadyForUse()
MarkForDeletion()
MoveToFront()
OnCommand(string)
RemoveActionSignalTarget(Panel)
Repaint()
RequestFocus(int?)
ScreenToLocal(int, int) -> int, int
SetAlpha(int)
SetAutoDelete(bool)
SetBgColor(Color)
SetBounds(int, int, int, int)
SetEnabled(bool)
SetFgColor(Color)
SetKeyBoardInputEnabled(bool)
SetMinimumSize(int, int)
SetMouseInputEnabled(bool)
SetName(string)
SetPaintBackgroundEnabled(bool)
SetPaintBackgroundType(int)
SetPaintBorderEnabled(bool)
SetPaintEnabled(bool)
SetParent(Panel)
SetPos(int, int)
SetPostChildPaintEnabled(bool)
SetProportional(bool)
SetScheme(string)
SetSize(int, int)
SetTabPosition(int)
SetTall(int)
SetVisible(bool)
SetWide(int)
SetZPos(int)
```

### `EditablePanel`

*Client only:*

```text
GetControlInt(string, int) -> int
GetControlString(string, string?) -> string
LoadControlSettings(string)
SetControlEnabled(string, bool)
SetControlInt(string, int)
SetControlString(string, string)
SetControlVisible(string, bool)
SetDialogVariable(string, string)
```

### `Frame`

*Client only:*

```text
Activate()
CanChainKeysToParent() -> bool
Close()
CloseModal()
DisableFadeEffect()
GetBottomRightSize() -> int
GetCaptionHeight() -> int
GetClipToParent() -> bool
GetCornerSize() -> int
GetDraggerSize() -> int
IsMinimized() -> bool
IsMoveable() -> bool
IsSizeable() -> bool
IsSmallCaption() -> bool
MoveToCenterOfScreen()
PlaceUnderCursor()
SetChainKeysToParent(bool)
SetClipToParent(bool)
SetCloseButtonVisible(bool)
SetDeleteSelfOnClose(bool)
SetMaximizeButtonVisible(bool)
SetMenuButtonResponsive(bool)
SetMenuButtonVisible(bool)
SetMinimizeButtonVisible(bool)
SetMoveable(bool)
SetSizeable(bool)
SetSmallCaption(bool)
SetTitle(string, bool?)
SetTitleBarVisible(bool)
```

### `TextEntry`

*Client only:*

```text
GetCaretLineColumn
GetCaretPos
GetMaximumCharCount
GetNumLines
GetSelectedText
GetSelection
GetText
GetTextLength
GotoTextEnd
GotoTextStart
InsertText
IsEditable
IsMultiline
SelectAllText
SelectNone
SetBackgroundColor
SetCaretPos
SetCatchEnterKey
SetEditable
SetFont
SetLineWrap
SetMaximumCharCount
SetMultiline
SetNumeric
SetSelection
SetSelectionColors
SetTabInsert
SetText
SetTextColor
SetTextHidden
SetVerticalScrollbar
Undo
```

### `RichText`

*Client only:*

```text
AppendText
GetText
GotoTextEnd
GotoTextStart
InsertColorChange
SetBackgroundColor
SetFont
SetText
SetTextColor
SetVerticalScrollbar
```

### `sound` and its channel

*Client only:*

```text
PlayURL()
PlayData(string, string, function)        -- needs sb_extras
```

The channel: `Play`, `Pause`, `Stop`, `SetVolume(n)`, `GetVolume`, `SetPos(Vector)`, `SetTime(s)`, `GetTime`, `GetLength`, `GetState`, `IsValid`, and with sb_extras `GetLevel() -> number`.

### `HTTP`

```text
HTTP(table) -> bool, string?
```

### `cam`

*Client only:*

```text
AngleToViewer(Vector, bool?) -> QAngle
End3D2D()
EyePos() -> Vector
Start3D2D(Vector, QAngle, number)
TextAngle(QAngle) -> QAngle
```

### `sbtext`

*Server only:*

```text
Create() -> Entity
GetText() -> string
SetColor(?, Color)
SetDoubleSided(?, bool?)
SetFacing(?, option, QAngle, bool?)
SetFont(?, option)
SetMaxDistance()
SetParent(?, Entity, Vector)
SetSize()
SetText(?, string)
```

### `sbaudio`

*Server only:*

```text
Play{ url =, players =, pos =, entity =, volume =, delay = } -> int
Stop(int?, players?)
PlayData{ data =, players =, pos =, entity =, volume =, delay = } -> int?, string?   -- needs sb_extras
Envelope(string, int) -> table?, number|string      -- needs sb_extras; also on the client
```

### `sbnet`

*Server:* `Send(Player?, string, string) -> bool, string?`, `Receive(string, function?)`.
*Client:* `SendToServer(string, string) -> bool, string?`, `Receive(string, function?)`.

### `sbtts`

*Server only, needs sb_extras:*

```text
Speak{ text =, voice =, rate =, entity =, steps =, done = } -> true, int | false, string
Voices() -> table
```

### `sbmic`

*Client only, needs sb_extras:* `Start() -> bool, string?`, `Stop() -> string? , string?`,
`IsRecording() -> bool`, `Available() -> bool`.

### `Button`

*Client only:*

```text
DoClick()
FireActionSignal()
ForceDepressed(bool)
GetButtonBgColor() -> Color
GetButtonFgColor() -> Color
IsArmed() -> bool
IsBlinking() -> bool
IsDepressed() -> bool
IsDrawingFocusBox() -> bool
IsSelected() -> bool
IsUseCaptureMouseEnabled() -> bool
SetArmed(bool)
SetArmedColor(Color, Color)
SetArmedSound(string)
SetBlink(bool)
SetBlinkColor(Color)
SetButtonBorderEnabled(bool)
SetCommand(string)
SetDefaultColor(Color, Color)
SetDepressedColor(Color, Color)
SetDepressedSound(string)
SetReleasedSound(string)
SetSelected(bool)
SetShouldPaint(bool)
SetText(string)
SetUseCaptureMouse(bool)
ShouldPaint() -> bool
SizeToContents()
```

### `CheckButton`

*Client only:*

```text
GetDisabledBgColor() -> Color
GetDisabledFgColor() -> Color
SetCheckButtonCheckable(bool)
SetSelected(bool)
```

### `PropertyDialog`

*Client only:*

```text
AddPage(PropertyPage, string)
ApplyChanges()
EnableApplyButton(bool)
GetActivePage() -> Panel
ResetAllData()
SetApplyButtonText(string)
SetApplyButtonVisible(bool)
SetCancelButtonText(string)
SetCancelButtonVisible(bool)
SetOKButtonText(string)
SetOKButtonVisible(bool)
```

### `PropertyPage`

*Client only:*

```text
HasUserConfigSettings() -> bool
```
