-- What players have made (server): one record per thing, used by undo, cleanup,
-- limits and saving. An "obj" record is an entity from SBLists, a "link" record
-- joins two of them (or one and the world). Records never assume their entities
-- are still there.

SB = SB or {}
SB.Records = {}

local groups = 0

-- records of one group are undone together
function SB.NewGroup()
  groups = groups + 1
  return groups
end

local limits = {
  prop = 500, ragdoll = 32, effect = 100, npc = 24, sent = 50, constraint = 200,
  thruster = 32, wheel = 32, button = 16, balloon = 24, hoverball = 24,
  dynamite = 16, light = 8, trail = 16, anim = 16,
}
local limitvars = {}
for kind, value in pairs( limits ) do
  limitvars[ kind ] = ConVar( "sbox_max" .. kind .. "s", tostring( value ), 0, "Most " .. kind .. "s a player may have" )
end

local MAX_EDICTS = 1700   -- of 2048; the engine stops the game when they run out

-- The player whose computer runs the game. A dedicated server has none: there
-- what only the host may do is done from its console.
function SB.IsHost( ply )
  return IsValid( ply ) and ply:entindex() == 1 and not engine.IsDedicatedServer()
end

-- The user id, not the entity index: whoever joins next takes the index of a
-- player who left, and would get that player's things to undo. What a leaver
-- made stays on the map and belongs to nobody.
function SB.Owner( ply )
  return IsValid( ply ) and ply:GetUserID() or 0
end

-- entities the clients never see (constraints and such) have index 0 like the
-- world, which UTIL.Remove refuses: they take the Kill input
local function remove( ent )
  if ( not IsValid( ent ) or ent:IsPlayer() ) then return end
  if ( ent:entindex() ~= 0 ) then
    UTIL.Remove( ent )
  elseif ( ent:GetClassname() ~= "worldspawn" ) then
    ent:AcceptInput( "Kill", NULL, NULL, 0 )
  end
end
SB.Kill = remove

local function dead( r )
  if ( r.t == "obj" ) then return not IsValid( r.ent ) end
  if ( r.a and not IsValid( r.a ) ) then return true end
  if ( r.b and not IsValid( r.b ) ) then return true end
  for _, e in ipairs( r.ents ) do
    if ( not IsValid( e ) ) then return true end
  end
  return false
end

-- removes a record with its entities, and what cannot stay without it
function SB.Remove( r )
  if ( r.gone ) then return end
  r.gone = true
  if ( r.onremove ) then pcall( r.onremove, r ) end
  for _, e in ipairs( r.ents or {} ) do remove( e ) end
  if ( r.t == "obj" ) then
    local ent = r.ent
    if ( IsValid( ent ) ) then
      for _, l in ipairs( SB.Records ) do
        if ( l.t == "link" and ( l.a == ent or l.b == ent ) ) then SB.Remove( l ) end
      end
      remove( ent )
    end
  elseif ( r.owns and r.b ) then
    -- an attached thing (thruster, wheel ...) goes with what it is attached to
    for _, o in ipairs( SB.Records ) do
      if ( o.t == "obj" and o.ent == r.b ) then SB.Remove( o ) end
    end
    remove( r.b )
  end
end

local function compact()
  local kept = {}
  for _, r in ipairs( SB.Records ) do
    if ( not r.gone ) then kept[ #kept + 1 ] = r end
  end
  SB.Records = kept
end

-- drops the records whose entities are gone (killed, broken, removed by others)
function SB.Sweep()
  for _, r in ipairs( SB.Records ) do
    if ( not r.gone and dead( r ) ) then SB.Remove( r ) end
  end
  compact()
end

function SB.Add( r )
  SB.Records[ #SB.Records + 1 ] = r
  return r
end

local function kindof( r )
  if ( r.t == "obj" ) then return r.cat end
  local type_ = SB.LinkTypes and SB.LinkTypes[ r.kind ]
  return type_ and type_.counts or "constraint"
end

-- true if the player may make one more of this kind
function SB.CheckLimit( ply, kind )
  SB.Sweep()
  local owner, count = SB.Owner( ply ), 0
  for _, r in ipairs( SB.Records ) do
    if ( r.owner == owner and kindof( r ) == kind ) then count = count + 1 end
  end
  local var = limitvars[ kind ]
  if ( var and count >= var:GetInt() ) then return false, "limit reached: " .. kind end
  if ( gEntList.NumberOfEdicts() >= MAX_EDICTS ) then return false, "the map is full" end
  return true
end

function SB.RecordOf( ent )
  for _, r in ipairs( SB.Records ) do
    if ( r.t == "obj" and r.ent == ent and not r.gone ) then return r end
  end
end

-- removes the last thing the player made
function SB.Undo( ply )
  SB.Sweep()
  local owner = SB.Owner( ply )
  for i = #SB.Records, 1, -1 do
    local r = SB.Records[ i ]
    if ( r.owner == owner ) then
      local group = r.group
      for j = #SB.Records, 1, -1 do
        local o = SB.Records[ j ]
        if ( o == r or ( group and o.group == group ) ) then SB.Remove( o ) end
      end
      compact()
      return true
    end
  end
  return false, "nothing to undo"
end

-- removes everything of the player, or of everyone without one
function SB.Cleanup( ply )
  SB.Sweep()
  local owner = ply and SB.Owner( ply )
  local n = 0
  for _, r in ipairs( SB.Records ) do
    if ( not owner or r.owner == owner ) then
      SB.Remove( r )
      n = n + 1
    end
  end
  compact()
  return true, n .. " removed"
end
