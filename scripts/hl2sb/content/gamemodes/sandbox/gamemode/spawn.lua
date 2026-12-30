-- Creating the things of SBLists (server).

SB = SB or {}

local CBaseEntity = _R.CBaseEntity

-- models are not precached up front: allow it while fn runs
local function precaching( fn, ... )
  local allowed = CBaseEntity.IsPrecacheAllowed()
  CBaseEntity.SetAllowPrecache( true )
  local ok, result = pcall( fn, ... )
  CBaseEntity.SetAllowPrecache( allowed )
  if ( not ok ) then error( result, 0 ) end
  return result
end
SB.Precaching = precaching

-- the class that makes a category that is not an NPC or a scripted entity
local classes = { ragdoll = "prop_ragdoll", button = "sb_button" }

-- Any installed model, by the id of SBModelId: what it spawns as is decided
-- here, from the model itself. Returns { id, model, kind, ... } or nil, why.
local MODELCATS = { prop = true, ragdoll = true, effect = true, model = true }
local MAX_BOX, FLAT = 1024, 1

local function modelentry( id )
  local key, skin, body = SBParseModelId( id )
  local model = key and sbox.FindModel( key )
  if ( not model ) then return nil, "that model is not installed" end
  local m, why = sbox.ModelInfo( model )
  if ( not m ) then return nil, why end
  local info = { id = id, model = model, mins = m.mins, maxs = m.maxs, body = body,
                 keys = skin and { skin = skin } or nil }
  if ( m.ragdoll ) then
    info.kind = "ragdoll"
  elseif ( m.solids > 0 ) then
    info.kind, info.class = "prop", "prop_physics_override"
  else
    -- no collision data: a box of its bounds, unless that makes no sense
    local x, y, z = m.maxs.x - m.mins.x, m.maxs.y - m.mins.y, m.maxs.z - m.mins.z
    if ( math.min( x, y, z ) >= FLAT and math.max( x, y, z ) <= MAX_BOX ) then
      info.kind, info.class = "prop", "sb_boxprop"
      -- about as heavy as wood, from what a crate to a car takes up
      info.mass = math.floor( math.min( math.max( x * y * z * 0.001, 2 ), 1000 ) )
    else
      info.kind, info.class = "effect", "sb_effect"
    end
  end
  return info
end
SB.ModelEntry = modelentry

local function entry( cat, id )
  if ( cat == "sent" ) then
    return SBFind( SBScripted( "entity" ), id )
  end
  local list = SBLists[ cat ]
  local found = list and SBFind( list, id )
  if ( found ) then return found end
  if ( MODELCATS[ cat ] and SBParseModelId( id ) ) then return modelentry( id ) end
end
SB.Entry = entry

local weaponchoices = {}
for _, v in ipairs( SBLists.npcweapons ) do weaponchoices[ v ] = true end

local function create( info, cat, pos, ang, weapon )
  local class = cat == "npc" and info.class or cat == "sent" and info.id or classes[ cat ] or info.class or "prop_physics"
  if ( info.model ) then CBaseEntity.PrecacheModel( info.model ) end
  local ent = CreateEntityByName( class )
  if ( not IsValid( ent ) ) then return nil end
  if ( info.model ) then
    ent:KeyValue( "model", info.model )
    ent:SetModel( info.model )
    ent.sb_model = info.model
  end
  for k, v in pairs( info.keys or {} ) do ent:KeyValue( k, v ) end
  if ( cat == "npc" ) then
    if ( not weapon ) then weapon = info.weapon end
    if ( weapon and weapon ~= "none" ) then ent:KeyValue( "additionalequipment", weapon ) end
  end
  ent:SetAbsOrigin( pos )
  ent:SetAbsAngles( ang )
  ent:DispatchSpawn()
  if ( not IsValid( ent ) ) then return nil end
  ent:Activate()
  if ( info.body ) then sbox.SetBodygroups( ent, info.body ) end
  if ( info.mass and not sbox.InitBoxPhysics( ent, info.mins, info.maxs, info.mass ) ) then
    UTIL.Remove( ent )
    return nil
  end
  return ent
end

-- The weapon to give the NPC of entry info when choice is asked for: the choice,
-- or nil for what it has anyway; and why the choice was not followed.
function SB.NPCWeapon( info, choice )
  if ( not choice or choice == "default" ) then return nil end
  local arms = SBLists.npcarms[ info.id ]
  if ( not arms ) then return nil end
  if ( choice == "none" or arms[ choice ] ) then return choice end
  return nil, info.name .. " cannot use the " .. SBLists.npcweaponnames[ choice ]:lower() .. ": spawned with the usual weapon"
end

-- Creates entry id of category cat at pos. opts: weapon, group, place (the
-- normal of the surface at pos, to put it on that surface).
-- Returns the record, or nil and why not.
function SB.SpawnObject( ply, cat, id, pos, ang, opts )
  opts = opts or {}
  local info, unknown = entry( cat, id )
  if ( not info ) then return nil, unknown or ( "unknown " .. tostring( cat ) ) end
  cat = info.kind or cat
  if ( opts.weapon and not weaponchoices[ opts.weapon ] ) then return nil, "unknown weapon" end
  local ok, why = SB.CheckLimit( ply, cat )
  if ( not ok ) then return nil, why end

  local weapon, note
  if ( cat == "npc" ) then weapon, note = SB.NPCWeapon( info, opts.weapon ) end
  local ent = precaching( create, info, cat, pos, ang, weapon )
  if ( not IsValid( ent ) ) then return nil, "could not create it" end
  if ( info.model and cat ~= "npc" and cat ~= "effect" and not ent:VPhysicsGetObject() ) then
    UTIL.Remove( ent )
    return nil, "it has no physics"
  end
  local n = opts.place
  if ( n and cat ~= "ragdoll" ) then
    -- move out of the surface by as much as the box reaches into it
    local mins, maxs = info.mins or ent:WorldAlignMins(), info.maxs or ent:WorldAlignMaxs()
    local out = math.max( -mins.x * n.x, -maxs.x * n.x, 0 ) + math.max( -mins.y * n.y, -maxs.y * n.y, 0 ) +
                math.max( -mins.z * n.z, -maxs.z * n.z, 0 )
    ent:Teleport( pos + n * ( out + 1 ), ang, Vector( 0, 0, 0 ) )
  end
  if ( note and IsValid( ply ) ) then UTIL.ClientPrint( ply, 4, note ) end
  ent.sb_owner = SB.Owner( ply )
  return SB.Add( { t = "obj", cat = cat, id = id, ent = ent, ents = {}, owner = ent.sb_owner,
                   group = opts.group or SB.NewGroup(), weapon = weapon } )
end

-- where the player looks: a trace result, or nil
function SB.EyeTrace( ply, distance )
  local start = ply:Weapon_ShootPosition()
  local forward = Vector()
  mathlib.AngleVectors( ply:EyeAngles(), forward )
  local tr = trace_t()
  UTIL.TraceLine( start, start + forward * ( distance or 4096 ), _E.MASK.SOLID, ply, 0, tr )
  if ( tr.startsolid or tr.fraction >= 1 ) then return nil end
  return tr
end

function SB.SpawnAtAim( ply, cat, id, weapon )
  -- "model": the server says what it is
  if ( cat == "model" ) then
    local info, why = modelentry( id )
    if ( not info ) then return nil, why end
    cat = info.kind
  end
  local tr = SB.EyeTrace( ply )
  if ( not tr ) then return nil, "look at a surface nearer to you" end
  local yaw = ply:EyeAngles().y
  -- people and creatures face the player
  if ( cat == "npc" or cat == "ragdoll" ) then yaw = yaw + 180 end
  local lift = ( cat == "ragdoll" and 48 ) or ( cat == "npc" and 8 ) or 32
  local n = tr.normal
  local place = ( cat == "prop" or cat == "sent" or cat == "effect" ) and n or nil
  if ( cat == "npc" ) then place = n end
  return SB.SpawnObject( ply, cat, id, tr.endpos + n * lift, QAngle( 0, yaw, 0 ), { weapon = weapon, place = place } )
end

local spawnable = { prop = true, ragdoll = true, npc = true, sent = true, model = true }

SB.AddAction( "spawn", function( ply, args )
  local cat, id, weapon = args[ 1 ], args[ 2 ], args[ 3 ]
  if ( not spawnable[ cat ] ) then return false, "unknown category" end
  local r, why = SB.SpawnAtAim( ply, cat, id, weapon )
  return r ~= nil, why
end, true )

SB.AddAction( "give", function( ply, args )
  local info = SBFind( SBLists.weapon, args[ 1 ] ) or SBFind( SBScripted( "weapon" ), args[ 1 ] )
  if ( not info ) then return false, "unknown weapon" end
  if ( not IsValid( ply:HasNamedPlayerItem( info.id ) ) ) then
    precaching( ply.GiveNamedItem, ply, info.id )
  end
  if ( info.ammo ) then ply:GiveAmmo( info.count, info.ammo ) end
  local weapon = ply:HasNamedPlayerItem( info.id )
  if ( not IsValid( weapon ) ) then return false, "could not give it" end
  ply:Weapon_Switch( weapon )
  return true
end, true )
