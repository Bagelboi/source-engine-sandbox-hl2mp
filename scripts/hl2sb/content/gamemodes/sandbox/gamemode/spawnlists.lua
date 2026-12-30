-- The lists of the spawn menu, shared by the server (which only spawns what is
-- in here) and the client (which only shows it). Plain tables: add a line to
-- add an entry. id: letters, digits, '_' and '-', unique within its list.

local function props( list )
  local out = {}
  for _, v in ipairs( list ) do
    out[ #out + 1 ] = { id = v[ 1 ], name = v[ 2 ], model = "models/" .. v[ 3 ] .. ".mdl" }
  end
  return out
end

SBLists = {}

SBLists.prop = props {
  { "crate",       "Wood crate",      "props_junk/wood_crate001a" },
  { "crate_long",  "Long crate",      "props_junk/wood_crate002a" },
  { "pallet",      "Pallet",          "props_junk/wood_pallet001a" },
  { "plasticcrate","Plastic crate",   "props_junk/plasticcrate01a" },
  { "box1",        "Cardboard box",   "props_junk/cardboard_box001a" },
  { "box2",        "Small box",       "props_junk/cardboard_box004a" },
  { "oildrum",     "Oil drum",        "props_c17/oildrum001" },
  { "explosive",   "Explosive drum",  "props_c17/oildrum001_explosive" },
  { "gascan",      "Gas can",         "props_junk/gascan001a" },
  { "propane",     "Propane tank",    "props_junk/propane_tank001a" },
  { "melon",       "Watermelon",      "props_junk/watermelon01" },
  { "cinder",      "Cinder block",    "props_junk/cinderblock01a" },
  { "saw",         "Saw blade",       "props_junk/sawblade001a" },
  { "cone",        "Traffic cone",    "props_junk/trafficcone001a" },
  { "bucket",      "Metal bucket",    "props_junk/metalbucket01a" },
  { "ibeam",       "I-beam",          "props_junk/ibeam01a" },
  { "dumpster",    "Dumpster",        "props_junk/trashdumpster01a" },
  { "cart",        "Push cart",       "props_junk/pushcart01a" },
  { "container",   "Cargo container", "props_wasteland/cargo_container01" },
  { "barricade",   "Barricade",       "props_wasteland/barricade001a" },
  { "fence",       "Wood fence",      "props_wasteland/wood_fence01a" },
  { "counter",     "Kitchen counter", "props_wasteland/kitchen_counter001a" },
  { "bench",       "Bench",           "props_c17/bench01a" },
  { "chair",       "Chair",           "props_c17/furniturechair001a" },
  { "table",       "Table",           "props_c17/furnituretable001a" },
  { "couch",       "Couch",           "props_c17/furniturecouch001a" },
  { "bed",         "Bed",             "props_c17/furniturebed001a" },
  { "bath",        "Bathtub",         "props_c17/furniturebathtub001a" },
  { "fridge",      "Fridge",          "props_c17/furniturefridge001a" },
  { "lockers",     "Lockers",         "props_c17/lockers001a" },
  { "desk",        "Desk",            "props_wasteland/controlroom_desk001a" },
  { "cabinet",     "File cabinet",    "props_wasteland/controlroom_filecabinet002a" },
  { "radio",       "Radio",           "props_lab/citizenradio" },
  { "monitor",     "Monitor",         "props_lab/monitor01a" },
  { "car",         "Car (hatchback)", "props_vehicles/car001a_phy" },
  { "car2",        "Car (sedan)",     "props_vehicles/car002a_physics" },
}

SBLists.ragdoll = props {
  { "male",     "Citizen (male)",   "humans/group01/male_07" },
  { "female",   "Citizen (female)", "humans/group01/female_02" },
  { "rebel",    "Rebel",            "humans/group03/male_04" },
  { "medic",    "Medic",            "humans/group03m/female_03" },
  { "combine",  "Combine soldier",  "combine_soldier" },
  { "police",   "Metrocop",         "police" },
  { "corpse",   "Charred corpse",   "humans/charple01" },
  { "alyx",     "Alyx",             "alyx" },
  { "barney",   "Barney",           "barney" },
  { "kleiner",  "Kleiner",          "kleiner" },
  -- the rest of Half-Life 2's people. Left out: medic female_01, whose file in
  -- the mod is another model's and does not match its vertices
  { "citizen_m1", "Citizen M1", "humans/group01/male_01" },
  { "citizen_m2", "Citizen M2", "humans/group01/male_02" },
  { "citizen_m3", "Citizen M3", "humans/group01/male_03" },
  { "citizen_m4", "Citizen M4", "humans/group01/male_04" },
  { "citizen_m5", "Citizen M5", "humans/group01/male_05" },
  { "citizen_m6", "Citizen M6", "humans/group01/male_06" },
  { "citizen_m8", "Citizen M8", "humans/group01/male_08" },
  { "citizen_m9", "Citizen M9", "humans/group01/male_09" },
  { "citizen_f1", "Citizen F1", "humans/group01/female_01" },
  { "citizen_f3", "Citizen F3", "humans/group01/female_03" },
  { "citizen_f4", "Citizen F4", "humans/group01/female_04" },
  { "citizen_f6", "Citizen F6", "humans/group01/female_06" },
  { "citizen_f7", "Citizen F7", "humans/group01/female_07" },
  { "refugee_m1", "Refugee M1", "humans/group02/male_01" },
  { "refugee_m2", "Refugee M2", "humans/group02/male_02" },
  { "refugee_m3", "Refugee M3", "humans/group02/male_03" },
  { "refugee_m4", "Refugee M4", "humans/group02/male_04" },
  { "refugee_m5", "Refugee M5", "humans/group02/male_05" },
  { "refugee_m6", "Refugee M6", "humans/group02/male_06" },
  { "refugee_m7", "Refugee M7", "humans/group02/male_07" },
  { "refugee_m8", "Refugee M8", "humans/group02/male_08" },
  { "refugee_m9", "Refugee M9", "humans/group02/male_09" },
  { "refugee_f1", "Refugee F1", "humans/group02/female_01" },
  { "refugee_f2", "Refugee F2", "humans/group02/female_02" },
  { "refugee_f3", "Refugee F3", "humans/group02/female_03" },
  { "refugee_f4", "Refugee F4", "humans/group02/female_04" },
  { "refugee_f6", "Refugee F6", "humans/group02/female_06" },
  { "refugee_f7", "Refugee F7", "humans/group02/female_07" },
  { "rebel_m1", "Rebel M1", "humans/group03/male_01" },
  { "rebel_m2", "Rebel M2", "humans/group03/male_02" },
  { "rebel_m3", "Rebel M3", "humans/group03/male_03" },
  { "rebel_m5", "Rebel M5", "humans/group03/male_05" },
  { "rebel_m6", "Rebel M6", "humans/group03/male_06" },
  { "rebel_m7", "Rebel M7", "humans/group03/male_07" },
  { "rebel_m8", "Rebel M8", "humans/group03/male_08" },
  { "rebel_m9", "Rebel M9", "humans/group03/male_09" },
  { "rebel_f1", "Rebel F1", "humans/group03/female_01" },
  { "rebel_f2", "Rebel F2", "humans/group03/female_02" },
  { "rebel_f3", "Rebel F3", "humans/group03/female_03" },
  { "rebel_f4", "Rebel F4", "humans/group03/female_04" },
  { "rebel_f6", "Rebel F6", "humans/group03/female_06" },
  { "rebel_f7", "Rebel F7", "humans/group03/female_07" },
  { "medic_m1", "Medic M1", "humans/group03m/male_01" },
  { "medic_m2", "Medic M2", "humans/group03m/male_02" },
  { "medic_m3", "Medic M3", "humans/group03m/male_03" },
  { "medic_m4", "Medic M4", "humans/group03m/male_04" },
  { "medic_m5", "Medic M5", "humans/group03m/male_05" },
  { "medic_m6", "Medic M6", "humans/group03m/male_06" },
  { "medic_m7", "Medic M7", "humans/group03m/male_07" },
  { "medic_m8", "Medic M8", "humans/group03m/male_08" },
  { "medic_m9", "Medic M9", "humans/group03m/male_09" },
  { "medic_f2", "Medic F2", "humans/group03m/female_02" },
  { "medic_f4", "Medic F4", "humans/group03m/female_04" },
  { "medic_f6", "Medic F6", "humans/group03m/female_06" },
  { "medic_f7", "Medic F7", "humans/group03m/female_07" },
  { "monk", "Father Grigori", "monk" },
  { "odessa", "Odessa Cubbage", "odessa" },
  { "eli", "Eli", "eli" },
  { "mossman", "Mossman", "mossman" },
  { "breen", "Breen", "breen" },
  { "gman", "G-Man", "gman_high" },
  { "prisonguard", "Prison guard", "combine_soldier_prisonguard" },
  { "elite", "Combine elite", "combine_super_soldier" },
  { "corpse2", "Charred corpse 2", "humans/charple02" },
  { "corpse3", "Charred corpse 3", "humans/charple03" },
  { "corpse4", "Charred corpse 4", "humans/charple04" },
  { "corpse5", "Corpse", "humans/corpse1" },
}

-- weapon: the default one. keys: keyvalues set before the NPC spawns.
SBLists.npc = {
  { id = "citizen",    name = "Citizen",          class = "npc_citizen" },
  { id = "rebel",      name = "Rebel",            class = "npc_citizen", weapon = "weapon_smg1", keys = { citizentype = "3" } },
  { id = "medic",      name = "Rebel medic",      class = "npc_citizen", weapon = "weapon_smg1", keys = { citizentype = "3", spawnflags = "131076" } },
  { id = "soldier",    name = "Combine soldier",  class = "npc_combine_s", weapon = "weapon_smg1", keys = { model = "models/combine_soldier.mdl" } },
  { id = "elite",      name = "Combine elite",    class = "npc_combine_s", weapon = "weapon_ar2", keys = { model = "models/combine_super_soldier.mdl" } },
  { id = "shotgunner", name = "Combine shotgun",  class = "npc_combine_s", weapon = "weapon_shotgun", keys = { model = "models/combine_soldier.mdl" } },
  { id = "police",     name = "Metrocop",         class = "npc_metropolice", weapon = "weapon_stunstick" },
  { id = "zombie",     name = "Zombie",           class = "npc_zombie" },
  { id = "poisonzombie", name = "Poison zombie",  class = "npc_poisonzombie" },
  { id = "headcrab",   name = "Headcrab",         class = "npc_headcrab" },
  { id = "fastcrab",   name = "Fast headcrab",    class = "npc_headcrab_fast" },
  { id = "blackcrab",  name = "Poison headcrab",  class = "npc_headcrab_black" },
  { id = "antlion",    name = "Antlion",          class = "npc_antlion" },
  { id = "vortigaunt", name = "Vortigaunt",       class = "npc_vortigaunt" },
  { id = "alyx",       name = "Alyx",             class = "npc_alyx", weapon = "weapon_pistol" },
  { id = "barney",     name = "Barney",           class = "npc_barney", weapon = "weapon_pistol" },
}

-- the choices of the NPC tab and the NPC spawner tool ("default": as above)
SBLists.npcweapons = { "default", "none", "weapon_pistol", "weapon_smg1", "weapon_ar2", "weapon_shotgun",
  "weapon_annabelle", "weapon_stunstick", "weapon_crowbar" }
SBLists.npcweaponnames = { default = "Default", none = "None", weapon_pistol = "Pistol", weapon_smg1 = "SMG",
  weapon_ar2 = "Pulse rifle", weapon_shotgun = "Shotgun", weapon_annabelle = "Annabelle",
  weapon_stunstick = "Stunstick", weapon_crowbar = "Crowbar" }

-- What each NPC that holds weapons can really use, as tried in the game. The
-- crossbow, RPG and .357 are not offered: no NPC ever fires them. NPCs that are
-- not listed hold no weapon, and the choice is ignored for them.
local function arms( ... )
  local t = { weapon_pistol = true, weapon_smg1 = true, weapon_ar2 = true, weapon_shotgun = true, weapon_annabelle = true }
  for _, v in ipairs( { ... } ) do t[ v ] = true end
  return t
end
local citizens, soldiers, officers = arms( "weapon_stunstick", "weapon_crowbar" ), arms(), arms( "weapon_stunstick" )
SBLists.npcarms = { citizen = citizens, rebel = citizens, medic = citizens, soldier = soldiers, elite = soldiers,
  shotgunner = soldiers, police = officers, alyx = officers, barney = officers }

-- scripted weapons are added to these by themselves
SBLists.weapon = {
  { id = "weapon_crowbar",    name = "Crowbar" },
  { id = "weapon_stunstick",  name = "Stunstick" },
  { id = "weapon_physcannon", name = "Gravity gun" },
  { id = "weapon_physgun",    name = "Physics gun" },
  { id = "weapon_toolgun",    name = "Tool gun" },
  { id = "weapon_pistol",     name = "Pistol",   ammo = "Pistol",   count = 90 },
  { id = "weapon_357",        name = ".357",     ammo = "357",      count = 18 },
  { id = "weapon_smg1",       name = "SMG",      ammo = "SMG1",     count = 135 },
  { id = "weapon_ar2",        name = "Pulse rifle", ammo = "AR2",   count = 90 },
  { id = "weapon_shotgun",    name = "Shotgun",  ammo = "Buckshot", count = 30 },
  { id = "weapon_crossbow",   name = "Crossbow", ammo = "XBowBolt", count = 10 },
  { id = "weapon_rpg",        name = "RPG",      ammo = "RPG_Round", count = 3 },
  { id = "weapon_frag",       name = "Grenade",  ammo = "Grenade",  count = 5 },
  { id = "weapon_slam",       name = "SLAM",     ammo = "slam",     count = 3 },
}

-- What the tools place. out: how far the model's origin sits from the surface.
-- Wheels have axle: the model's own axis it turns about ("x" or "y"); the
-- others stand with their top away from the surface.
-- or_: { model, out } used in place of a model that is not installed (those of
-- the Garry's Mod 9 pack, scripts/hl2sb/install_gmod9_assets.ps1). The ids stay
-- the same either way, so saves load with and without the pack. The client has
-- no filesystem and only shows the names.
local function parts( list )
  local out = {}
  for i, v in ipairs( list ) do
    local model, gap = "models/" .. v[ 3 ] .. ".mdl", v[ 4 ]
    if ( v.or_ and filesystem and not filesystem.FileExists( model, "GAME" ) ) then
      model, gap = "models/" .. v.or_[ 1 ] .. ".mdl", v.or_[ 2 ]
    end
    out[ i ] = { id = v[ 1 ], name = v[ 2 ], model = model, out = gap, axle = v[ 5 ], class = v.class }
  end
  return out
end
SBLists.thruster = parts {
  { "thruster", "Thruster",  "dav0r/thruster", 0.5, or_ = { "props_junk/propanecanister001a", 11.5 },
    class = "prop_physics_override" }, -- the model has no prop data
  { "canister", "Canister", "props_junk/propanecanister001a", 11.5 },
  { "paintcan", "Paint can", "props_junk/metal_paintcan001a", 7 },
}
SBLists.wheel = parts {
  { "car",   "Car wheel",   "props_vehicles/carparts_wheel01a", 6, "y" },
  { "tire",  "Tyre",        "props_vehicles/carparts_tire01a", 6, "y" },
  { "small", "Small tyre",  "props_vehicles/tire001c_car", 5, "x" },
  { "apc",   "APC wheel",   "props_vehicles/apc_tire001", 12, "x" },
}
SBLists.button = parts {
  { "button",  "Button",      "dav0r/buttons/button", 0.5, or_ = { "props_c17/consolebox05a", 1 } },
  { "switch",  "Switch",      "dav0r/buttons/switch", 0.5, or_ = { "props_c17/consolebox05a", 1 } },
  { "console", "Console box", "props_c17/consolebox05a", 1 },
  { "jar",     "Jar",         "props_lab/jar01a", 8 },
}
SBLists.balloon = parts {
  { "melon", "Melon", "props_junk/watermelon01", 24 },
  { "jar",   "Jar",   "props_lab/jar01a", 24 },
}
SBLists.hoverball = parts {
  { "melon", "Melon", "props_junk/watermelon01", 9 },
  { "can",   "Can",   "props_junk/popcan01a", 4 },
}
SBLists.dynamite = parts {
  { "c4",       "C4 charge", "weapons/w_c4_planted", 0.5, or_ = { "props_junk/propanecanister001a", 11.5 } },
  { "canister", "Canister", "props_junk/propanecanister001a", 11.5 },
  { "jar",      "Jar",      "props_lab/jar01a", 8 },
}
SBLists.light = parts {
  { "jar", "Jar", "props_lab/jar01a", 8 },
  { "can", "Can", "props_junk/popcan01a", 4 },
}

-- never offered as scripted entities or weapons (bases and internal ones)
SBLists.hidden = {
  sb_button = true, prop_scripted = true, trigger_scripted = true, trigger_changelevel_scripted = true,
  weapon_hl2mpbase_scriptedweapon = true, weapon_toolgun = true,
}

-- Any installed model has an id too, for requests and saves: its key
-- (sbox.ModelKey), then a skin and body groups if not the model's own, as in
-- "m0123abcd.s1.B010000000".
function SBModelId( model, skin, body )
  return sbox.ModelKey( model ) .. ( skin and ( ".s" .. skin ) or "" ) .. ( body and ( "." .. body ) or "" )
end

-- key, skin, body of such an id, or nil
function SBParseModelId( id )
  local key, rest = tostring( id ):match( "^(m%x%x%x%x%x%x%x%x)(.*)$" )
  if ( not key ) then return nil end
  local skin, after = rest:match( "^%.s(%d%d?)(.*)$" )
  if ( skin ) then rest = after end
  local body = rest:match( "^%.(B%d+)$" )
  if ( rest ~= "" and not body ) then return nil end
  return key, skin, body
end

function SBFind( list, id )
  for _, v in ipairs( list ) do
    if ( v.id == id ) then return v end
  end
end

-- Scripted entities or weapons known to this Lua state, those of addons too,
-- as { id, name }. kind: "entity" or "weapon".
function SBScripted( kind )
  require( kind )
  local all
  if ( kind == "entity" ) then all = entity.getentities() else all = weapon.getweapons() end
  local out = {}
  for class, t in pairs( all ) do
    if ( not SBLists.hidden[ class ] and t.Spawnable ~= false and class:match( "^[%w_%-]+$" ) and #class <= 32
         and ( kind == "weapon" or t.__factory == "CBaseAnimating" ) ) then
      local name = kind == "weapon" and t.printname or t.PrintName
      out[ #out + 1 ] = { id = class, name = name or class }
    end
  end
  table.sort( out, function( a, b ) return a.id < b.id end )
  return out
end

-- The tool gun's tools, in menu order. help: what to do at stage 0, 1 ... (the
-- number of things picked). settings: kind "num" (min, max, step), "bool" or
-- "choice" (values). The server clamps and checks every value against this.
-- Help texts follow gmod's tool stools (Facepunch/garrysmod, commit 48bccb3,
-- gamemodes/sandbox/entities/weapons/gmod_tool/stools).
local function num( key, name, def, min, max, step )
  return { key = key, name = name, kind = "num", def = def, min = min, max = max, step = step }
end
local function bool( key, name, def )
  return { key = key, name = name, kind = "bool", def = def and "1" or "0" }
end
local function choice( key, name, values, def )
  return { key = key, name = name, kind = "choice", values = values, def = def or values[ 1 ] }
end
SBSettingTypes = { num = num, bool = bool, choice = choice }

SBLists.tools = {
  { id = "weld", name = "Weld",
    help = { "Left: pick a thing to weld", "Left: pick what to weld it to (or the world)" },
    reload = "Reload: remove welds",
    settings = { num( "forcelimit", "Break force", 0, 0, 100000, 1000 ), bool( "nocollide", "No collide", false ) } },
  { id = "axis", name = "Axis",
    help = { "Left: click the face to turn about", "Left: pick what to hinge it to (or the world)" },
    reload = "Reload: remove hinges",
    settings = { num( "friction", "Friction", 0, 0, 5000, 50 ), bool( "nocollide", "No collide", true ) } },
  { id = "nocollide", name = "No-collide",
    help = { "Left: pick the first thing", "Left: pick the second thing" },
    reload = "Reload: make it collide again", settings = {} },
  { id = "remover", name = "Remover",
    help = { "Left: remove a thing.  Right: remove only what joins it" }, settings = {} },
  { id = "npc", name = "NPC spawner",
    help = { "Left: spawn the chosen NPC" },
    settings = {} },
}

local function add( t ) SBLists.tools[ #SBLists.tools + 1 ] = t end

SBLists.colors = {
  { id = "white", rgb = { 255, 255, 255 } }, { id = "red", rgb = { 230, 50, 40 } },
  { id = "green", rgb = { 60, 200, 70 } },   { id = "blue", rgb = { 50, 110, 230 } },
  { id = "yellow", rgb = { 240, 220, 40 } }, { id = "orange", rgb = { 240, 140, 30 } },
  { id = "purple", rgb = { 160, 70, 210 } }, { id = "black", rgb = { 30, 30, 30 } },
}
local colornames = {}
for i, c in ipairs( SBLists.colors ) do colornames[ i ] = c.id end

add { id = "ballsocket", name = "Ball socket",
  help = { "Left: pick a thing, where it turns", "Left: pick what to join it to (or the world)" },
  reload = "Reload: remove ball sockets", settings = { bool( "nocollide", "No collide", true ) } }
add { id = "rope", name = "Rope",
  help = { "Left: pick the first point", "Left: pick the second point" }, reload = "Reload: remove ropes",
  settings = { num( "addlength", "Extra length", 0, -200, 1000, 10 ), bool( "rigid", "Rigid", false ),
               num( "width", "Width", 2, 1, 10, 1 ) } }
add { id = "elastic", name = "Elastic",
  help = { "Left: pick the first point", "Left: pick the second point" }, reload = "Reload: remove elastics",
  settings = { num( "constant", "Strength", 500, 50, 10000, 250 ), num( "damping", "Damping", 3, 0, 50, 1 ),
               num( "width", "Width", 2, 1, 10, 1 ) } }
add { id = "colour", name = "Colour",
  help = { "Left: paint.  Right: back to normal" },
  settings = { choice( "color", "Colour", colornames, "red" ), num( "alpha", "Opacity", 255, 40, 255, 25 ) } }
add { id = "physprop", name = "Freeze / weight",
  help = { "Left: apply.  Right: unfreeze" }, reload = "Reload: moving, with gravity",
  settings = { bool( "freeze", "Freeze", true ), bool( "gravity", "Gravity", true ),
               num( "mass", "Mass (0: keep)", 0, 0, 5000, 25 ) } }

local function ids( list )
  local out = {}
  for i, v in ipairs( list ) do out[ i ] = v.id end
  return out
end
local function model( cat ) return choice( "model", "Model", ids( SBLists[ cat ] ) ) end

add { id = "animate", name = "Animation",
  help = { "Right: animate a thing.  Left: list its animations again" },
  reload = "Reload: stop its animations", settings = {} }
add { id = "thruster", name = "Thruster", help = { "Left: put a thruster on a thing. Push: away from you" },
  reload = "Reload: take thrusters off",
  settings = { model( "thruster" ), num( "force", "Force", 900, 100, 6000, 100 ) },
  power = { { "thrust", "Thrusters on/off" } } }
add { id = "wheel", name = "Wheel", help = { "Left: put a wheel on the side of a thing" },
  reload = "Reload: take wheels off",
  settings = { model( "wheel" ), num( "torque", "Power", 3000, 500, 20000, 500 ), bool( "reverse", "Reversed", false ) },
  power = { { "wheelfwd", "Wheels forward on/off" }, { "wheelback", "Wheels back on/off" } } }
add { id = "button", name = "Button", help = { "Left: place a button. Use it (E) to switch things" },
  settings = { model( "button" ), choice( "target", "Switches", { "thrust", "wheelfwd", "wheelback", "dynamite" } ) } }
add { id = "balloon", name = "Balloon", help = { "Left: tie a balloon to a thing or the ground" },
  settings = { model( "balloon" ), num( "lift", "Lift (mass)", 60, 10, 500, 10 ), num( "length", "Rope", 64, 16, 512, 16 ),
               choice( "color", "Colour", colornames, "red" ) } }
add { id = "hoverball", name = "Hoverball", help = { "Left: fix a hoverball to a thing, it holds its height" },
  settings = { model( "hoverball" ), num( "height", "Raise by", 0, 0, 512, 16 ) },
  power = { { "hoverup", "Hoverballs up" }, { "hoverdown", "Hoverballs down" } } }
add { id = "dynamite", name = "Dynamite", help = { "Left: place dynamite" },
  settings = { model( "dynamite" ), num( "damage", "Damage", 150, 25, 500, 25 ) },
  power = { { "dynamite", "Explode my dynamite" } } }
add { id = "light", name = "Light", help = { "Left: place a light" },
  settings = { model( "light" ), choice( "color", "Colour", colornames ),
               num( "distance", "Reach", 256, 64, 1024, 64 ), num( "brightness", "Brightness", 2, 1, 6, 1 ) } }
add { id = "trail", name = "Trail", help = { "Left: give a thing a trail" }, reload = "Reload: take trails off",
  settings = { choice( "color", "Colour", colornames, "blue" ), num( "width", "Width", 16, 2, 64, 2 ),
               num( "life", "Seconds", 2, 1, 10, 1 ) } }

add { id = "duplicator", name = "Duplicator",
  help = { "Right: copy what you aim at and all joined to it.  Left: paste" }, settings = {} }

do
  local ids = {}
  for i, v in ipairs( SBLists.npc ) do ids[ i ] = v.id end
  local tool = SBFind( SBLists.tools, "npc" )
  tool.settings = { choice( "npc", "NPC", ids ), choice( "weapon", "Weapon", SBLists.npcweapons ) }
end
