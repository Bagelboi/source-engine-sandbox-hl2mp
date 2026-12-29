-- Saving and copying what was built (server). A save is a text file of lines
-- "obj key=value ..." and "link key=value ...". It is only ever read as data:
-- never run, and everything in it is checked again like a menu request (ids
-- from SBLists, numbers clamped, limits).
-- The idea is gmod's save and duplicator (lua/includes/modules/duplicator.lua,
-- gamemodes/sandbox/entities/weapons/gmod_tool/stools/duplicator.lua,
-- Facepunch/garrysmod, commit 48bccb3); the code and format are our own.

require( "concommand" )

SB = SB or {}

local FOLDER = "sb_saves"       -- under hl2sb
local MAX_SIZE = 256 * 1024
local MAX_RECORDS = 600
local HEADER = "HL2SBSAVE 1"

-- what a link's params may be
local function colorids()
  local out = {}
  for i, c in ipairs( SBLists.colors ) do out[ i ] = c.id end
  return out
end
local flag = { "0", "1" }
local PARAMS = {
  weld       = { forcelimit = { 0, 100000 }, nocollide = flag },
  axis       = { friction = { 0, 5000 }, nocollide = flag },
  ballsocket = { nocollide = flag },
  nocollide  = {},
  rope       = { addlength = { -200, 1000 }, rigid = flag, width = { 1, 10 } },
  elastic    = { constant = { 50, 10000 }, damping = { 0, 50 }, width = { 1, 10 } },
  thruster   = { force = { 100, 6000 } },
  wheel      = { torque = { 500, 20000 }, reverse = flag },
  button     = { target = { "thrust", "wheelfwd", "wheelback", "dynamite" } },
  balloon    = { lift = { 10, 500 }, length = { 16, 512 }, color = colorids() },
  hover      = { height = { 0, 512 }, z = { -16384, 16384 } },
  dynamite   = { damage = { 25, 500 } },
  light      = { color = colorids(), distance = { 64, 1024 }, brightness = { 1, 6 } },
  trail      = { color = colorids(), width = { 2, 64 }, life = { 1, 10 } },
}

local CATEGORIES = { prop = true, effect = true, ragdoll = true, npc = true, sent = true, thruster = true, wheel = true,
                     button = true, balloon = true, hoverball = true, dynamite = true, light = true }

-- nil unless a plain decimal number (no "nan", "inf" or exponents); clamped
local function number( v, min, max )
  v = tostring( v )
  if ( not ( v:match( "^%-?%d+$" ) or v:match( "^%-?%d+%.%d+$" ) ) ) then return nil end
  return math.min( math.max( tonumber( v ), min ), max )
end

local function vector( text, limit )
  local x, y, z = tostring( text ):match( "^([^,]+),([^,]+),([^,]+)$" )
  x, y, z = number( x, -1e9, 1e9 ), number( y, -1e9, 1e9 ), number( z, -1e9, 1e9 )
  -- a place outside the map is not moved into it: the record is dropped
  if ( x and y and z and math.abs( x ) <= limit and math.abs( y ) <= limit and math.abs( z ) <= limit ) then
    return Vector( x, y, z )
  end
end

local function vtext( v )
  return string.format( "%.3f,%.3f,%.3f", v.x, v.y, v.z )
end

-- the state of the records given (objects and the links among them):
-- { objs = { ... }, links = { ... } }
function SB.Snapshot( include_ )
  SB.Sweep()
  local snap = { objs = {}, links = {} }
  local index = {}
  for _, r in ipairs( SB.Records ) do
    -- the animation tool's things are not saved: what they play is not in a list
    if ( r.t == "obj" and r.cat ~= "anim" and r.cat ~= "text3d" and include_( r ) ) then
      local ent = r.ent
      local a = ent:GetAbsAngles()
      local o = { cat = r.cat, id = r.id, pos = ent:GetAbsOrigin(), ang = QAngle( a.x, a.y, a.z ),
                  weapon = r.weapon, color = ent.sb_color, alpha = ent.sb_alpha, mass = ent.sb_mass }
      local p = r.cat ~= "npc" and ent:VPhysicsGetObject()
      if ( p ) then
        o.frozen = not p:IsMotionEnabled()
        o.nograv = not p:IsGravityEnabled()
      end
      snap.objs[ #snap.objs + 1 ] = o
      index[ ent:entindex() ] = #snap.objs
    end
  end
  for _, l in ipairs( SB.Records ) do
    if ( l.t == "link" ) then
      local a = l.a and index[ l.a:entindex() ]
      local b = l.b and index[ l.b:entindex() ]
      -- both ends saved, or the world
      if ( ( not l.a or a ) and ( not l.b or b ) and ( a or b ) ) then
        local p = {}
        for k, v in pairs( l.p ) do p[ k ] = v end
        if ( l.kind == "hover" ) then p.z = l.z end
        snap.links[ #snap.links + 1 ] = { kind = l.kind, a = a, b = b, pa = l.pa, pb = l.pb, ax = l.ax,
                                          p = p, owns = l.owns }
      end
    end
  end
  return snap
end

function SB.Encode( snap )
  local out = { HEADER }
  for _, o in ipairs( snap.objs ) do
    local line = "obj cat=" .. o.cat .. " id=" .. o.id .. " pos=" .. vtext( o.pos ) .. " ang=" .. vtext( o.ang )
    if ( o.weapon ) then line = line .. " weapon=" .. o.weapon end
    if ( o.color ) then line = line .. " color=" .. o.color .. " alpha=" .. ( o.alpha or 255 ) end
    if ( o.mass ) then line = line .. " mass=" .. o.mass end
    if ( o.frozen ) then line = line .. " frozen=1" end
    if ( o.nograv ) then line = line .. " nograv=1" end
    out[ #out + 1 ] = line
  end
  for _, l in ipairs( snap.links ) do
    local line = "link kind=" .. l.kind .. " a=" .. ( l.a or 0 ) .. " b=" .. ( l.b or 0 ) ..
                 " pa=" .. vtext( l.pa ) .. " pb=" .. vtext( l.pb ) .. " ax=" .. vtext( l.ax )
    if ( l.owns ) then line = line .. " owns=1" end
    for k, v in pairs( l.p ) do line = line .. " p." .. k .. "=" .. tostring( v ) end
    out[ #out + 1 ] = line
  end
  return table.concat( out, "\n" ) .. "\n"
end

-- text of a file to a snapshot. Lines that are not understood are left out.
function SB.Decode( text )
  if ( #text > MAX_SIZE ) then return nil, "the save is too big" end
  if ( text:sub( 1, #HEADER ) ~= HEADER ) then return nil, "not a save" end
  local snap = { objs = {}, links = {} }
  local index = {}     -- the number an obj line has in the file, to its place
  local lines, objects = 0, 0
  for line in text:gmatch( "[^\r\n]+" ) do
    local what = line:match( "^(%a+) " )
    local f = {}
    for k, v in line:gmatch( "([%a%.]+)=([%w_%.,%-]+)" ) do f[ k ] = v end
    lines = lines + 1
    if ( lines > MAX_RECORDS ) then break end
    if ( what == "obj" ) then
      objects = objects + 1
      local pos, ang = vector( f.pos, 16384 ), vector( f.ang, 36000 )
      if ( CATEGORIES[ f.cat ] and f.id and SB.Entry( f.cat, f.id ) and pos and ang ) then
        snap.objs[ #snap.objs + 1 ] = { cat = f.cat, id = f.id, pos = pos, ang = QAngle( ang.x, ang.y, ang.z ),
          weapon = f.weapon, color = f.color, alpha = number( f.alpha, 40, 255 ), mass = number( f.mass, 1, 5000 ),
          frozen = f.frozen == "1", nograv = f.nograv == "1" }
        index[ objects ] = #snap.objs
      end
    elseif ( what == "link" and PARAMS[ f.kind ] ) then
      local na, nb = tonumber( f.a ), tonumber( f.b )
      local a, b = na and index[ na ], nb and index[ nb ]
      local pa, pb, ax = vector( f.pa, 16384 ), vector( f.pb, 16384 ), vector( f.ax, 16384 )
      -- 0 is the world; a missing object drops the link
      -- an entity's own points are near it: far ones give forces the physics cannot take
      local near = pa and pb and ax and ( na == 0 or ( pa:Length() <= 1024 and ax:Length() <= 1024 ) )
                   and ( nb == 0 or pb:Length() <= 1024 )
      if ( na and nb and ( na == 0 or a ) and ( nb == 0 or b ) and ( a or b ) and near ) then
        local p = {}
        for name, rule in pairs( PARAMS[ f.kind ] ) do
          local v = f[ "p." .. name ]
          if ( v ) then
            if ( type( rule[ 1 ] ) == "number" ) then p[ name ] = number( v, rule[ 1 ], rule[ 2 ] )
            else
              for _, allowed in ipairs( rule ) do
                if ( allowed == v ) then p[ name ] = v end
              end
            end
          end
        end
        snap.links[ #snap.links + 1 ] = { kind = f.kind, a = a, b = b, pa = pa, pb = pb, ax = ax, p = p,
                                          owns = f.owns == "1" }
      end
    end
  end
  return snap
end

-- turns v about the vertical through from, then moves from to "to"
local function place( v, move )
  if ( not move ) then return v end
  local d = v - move.from
  local c, s = math.cos( math.rad( move.yaw ) ), math.sin( math.rad( move.yaw ) )
  return move.to + Vector( d.x * c - d.y * s, d.x * s + d.y * c, d.z )
end
SB.Moved = place

-- makes what is in a snapshot, all one undo. move: { from, to, yaw } or nil.
-- Returns how many objects were made and how many records could not be.
function SB.Restore( ply, snap, move )
  local group = SB.NewGroup()
  local ents = {}
  local made, failed = 0, 0
  for i, o in ipairs( snap.objs ) do
    local ang = QAngle( o.ang.x, o.ang.y + ( move and move.yaw or 0 ), o.ang.z )
    local r = SB.SpawnObject( ply, o.cat, o.id, place( o.pos, move ), ang, { group = group, weapon = o.weapon } )
    if ( r ) then
      made = made + 1
      ents[ i ] = r.ent
      if ( o.color ) then SB.Paint( r.ent, o.color, o.alpha or 255 ) end
      local p = o.cat ~= "npc" and r.ent:VPhysicsGetObject()
      if ( p ) then
        if ( o.mass ) then
          p:SetMass( o.mass )
          r.ent.sb_mass = o.mass
        end
        if ( o.nograv ) then p:EnableGravity( false ) end
        if ( o.frozen ) then p:EnableMotion( false ) end
      end
    else
      failed = failed + 1
    end
  end
  for _, l in ipairs( snap.links ) do
    local a, b = l.a and ents[ l.a ], l.b and ents[ l.b ]
    if ( ( l.a and not a ) or ( l.b and not b ) ) then
      failed = failed + 1
    else
      -- the world's points move with the copy, the entities' own go with them
      local pa = a and l.pa or place( l.pa, move )
      local pb = b and l.pb or place( l.pb, move )
      local ax = a and l.ax or place( l.ax, move )
      local p = {}
      for k, v in pairs( l.p ) do p[ k ] = v end
      if ( p.z and move ) then p.z = p.z + move.to.z - move.from.z end
      if ( not SB.LinkLocal( ply, l.kind, a, b, pa, pb, ax, p, { group = group, owns = l.owns } ) ) then
        failed = failed + 1
      end
    end
  end
  return made, failed
end

local devices = { con = true, prn = true, aux = true, nul = true }

-- the file of a save of this map, or nil if the name is not a plain one
function SB.SavePath( name )
  if ( type( name ) ~= "string" or #name > 32 or not name:match( "^[%w_%-]+$" ) ) then return nil end
  local low = name:lower()
  if ( devices[ low ] or low:match( "^com%d$" ) or low:match( "^lpt%d$" ) ) then return nil end
  local world = gEntList.FindEntityByClassname( NULL, "worldspawn" )
  local map = world:GetModelName():match( "([%w_%-]+)%.bsp$" ) or "unknown"
  return FOLDER .. "/" .. map .. "/" .. name .. ".txt", FOLDER .. "/" .. map
end

function SB.Save( ply, name )
  local path, folder = SB.SavePath( name )
  if ( not path ) then return false, "a save name is letters, digits, _ and -" end
  local owner = SB.Owner( ply )
  local snap = SB.Snapshot( function( r ) return r.owner == owner end )
  if ( #snap.objs == 0 ) then return false, "there is nothing to save" end
  filesystem.CreateDirHierarchy( folder, "MOD" )
  local file = filesystem.Open( path, "wb", "MOD" )
  if ( tostring( file ) == "FILESYSTEM_INVALID_HANDLE" ) then return false, "could not write the save" end
  filesystem.Write( SB.Encode( snap ), file )
  filesystem.Close( file )
  return true, "saved " .. #snap.objs .. " things as " .. name
end

function SB.Load( ply, name )
  local path = SB.SavePath( name )
  if ( not path ) then return false, "a save name is letters, digits, _ and -" end
  if ( not filesystem.FileExists( path, "MOD" ) ) then return false, "no save " .. name .. " for this map" end
  local size = filesystem.Size( path, "MOD" )
  if ( size > MAX_SIZE ) then return false, "the save is too big" end
  local file = filesystem.Open( path, "rb", "MOD" )
  if ( tostring( file ) == "FILESYSTEM_INVALID_HANDLE" ) then return false, "could not read the save" end
  local _, text = filesystem.Read( size, file )
  filesystem.Close( file )
  local snap, why = SB.Decode( text )
  if ( not snap ) then return false, why end
  local made, failed = SB.Restore( ply, snap )
  return made > 0, "loaded " .. made .. " things" .. ( failed > 0 and ( ", " .. failed .. " could not be" ) or "" )
end

SB.AddAction( "save", function( ply, args ) return SB.Save( ply, args[ 1 ] ) end, true )
SB.AddAction( "load", function( ply, args ) return SB.Load( ply, args[ 1 ] ) end, true )

local function command( action )
  concommand.Create( "hl2sb_" .. action, function( ply, cmd, argstring )
    if ( not IsValid( ply ) ) then return end
    local _, message = SB.Request( ply, action .. " " .. tostring( argstring ) )
    if ( message ) then
      UTIL.ClientPrint( ply, 3, message )
      print( message )
    end
  end, action .. " what you built: hl2sb_" .. action .. " <name>" )
end
command( "save" )
command( "load" )
