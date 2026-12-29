-- Joining things (server). A link record keeps its points in the joined
-- entities' own coordinates, so it can be saved and made again wherever they
-- are now. The constraints themselves are the engine's (phys_constraint,
-- phys_hinge ...), which find their targets by name.

SB = SB or {}
SB.LinkTypes = {}

local names = 0

function SB.Name( ent )
  local name = ent:GetEntityName()
  if ( name ~= "" ) then
    -- a map's own name is kept if it names this entity alone
    if ( gEntList.FindEntityByName( NULL, name ) == ent and
         not IsValid( gEntList.FindEntityByName( ent, name ) ) ) then return name end
  end
  repeat
    names = names + 1
    name = "sb_" .. names
  until not IsValid( gEntList.FindEntityByName( NULL, name ) )
  ent:SetName( name )
  return name
end

local function nameof( ent )
  if ( ent ) then return SB.Name( ent ) end
  return ""   -- the world
end

function SB.ToWorld( ent, v )
  if ( not ent ) then return v end
  local out = Vector()
  ent:EntityToWorldSpace( v, out )
  return out
end

function SB.ToLocal( ent, v )
  if ( not ent ) then return v end
  local out = Vector()
  ent:WorldToEntitySpace( v, out )
  return out
end

function SB.VectorString( v )
  return string.format( "%.3f %.3f %.3f", v.x, v.y, v.z )
end

-- an entity of the engine's, with keyvalues set before it spawns
function SB.Make( class, pos, keys, ang, parent )
  local ent = CreateEntityByName( class )
  if ( not IsValid( ent ) ) then error( "no entity " .. class, 0 ) end
  ent:SetAbsOrigin( pos )
  if ( ang ) then ent:SetAbsAngles( ang ) end
  for k, v in pairs( keys or {} ) do ent:KeyValue( k, tostring( v ) ) end
  ent:DispatchSpawn()
  if ( IsValid( ent ) and parent ) then ent:SetParent( parent ) end
  if ( IsValid( ent ) ) then ent:Activate() end
  return ent
end

-- the link types: build( l, wa, wb, wax ) returns the entities it made, the one
-- without which the link is gone first. wa, wb, wax: world positions now.

SB.LinkTypes.weld = {
  build = function( l, wa )
    return { SB.Make( "phys_constraint", wa, { attach1 = nameof( l.a ), attach2 = nameof( l.b ),
      forcelimit = l.p.forcelimit or 0, spawnflags = l.p.nocollide == "1" and 1 or 0 } ) }
  end,
}

SB.LinkTypes.axis = {
  needsaxis = true,
  build = function( l, wa, wb, wax )
    return { SB.Make( "phys_hinge", wa, { attach1 = nameof( l.a ), attach2 = nameof( l.b ),
      hingeaxis = SB.VectorString( wax ), hingefriction = l.p.friction or 0,
      spawnflags = l.p.nocollide == "0" and 0 or 1 } ) }
  end,
}

SB.LinkTypes.nocollide = {
  needsboth = true,
  build = function( l, wa )
    local pair = SB.Make( "logic_collision_pair", wa,
      { attach1 = nameof( l.a ), attach2 = nameof( l.b ), startdisabled = 1 } )
    l.onremove = function()
      if ( IsValid( pair ) and IsValid( l.a ) and IsValid( l.b ) ) then
        pair:AcceptInput( "EnableCollisions", NULL, NULL, 0 )
      end
    end
    return { pair }
  end,
}

-- the rope one sees: two keyframe_ropes, each moving with what it is on
function SB.Rope( a, b, wa, wb, width, slack )
  local tail = "sb_rope" .. SB.NewGroup() .. "_" .. math.random( 1, 1000000 )
  local finish = SB.Make( "keyframe_rope", wb, { targetname = tail, Width = width }, nil, b )
  local start = SB.Make( "keyframe_rope", wa,
    { NextKey = tail, Width = width, Slack = math.floor( slack or 0 ), RopeMaterial = "cable/rope.vmt" }, nil, a )
  return start, finish
end

SB.LinkTypes.ballsocket = {
  build = function( l, wa )
    return { SB.Make( "phys_ballsocket", wa, { attach1 = nameof( l.a ), attach2 = nameof( l.b ),
      spawnflags = l.p.nocollide == "0" and 0 or 1 } ) }
  end,
}

SB.LinkTypes.rope = {
  needslength = true,
  build = function( l, wa, wb )
    local addlength = tonumber( l.p.addlength ) or 0
    local con = SB.Make( "phys_lengthconstraint", wa, { attach1 = nameof( l.a ), attach2 = nameof( l.b ),
      attachpoint = SB.VectorString( wb ), addlength = addlength, spawnflags = l.p.rigid == "1" and 2 or 0 } )
    local start, finish = SB.Rope( l.a, l.b, wa, wb, l.p.width or 2, math.max( addlength, 0 ) )
    return { con, start, finish }
  end,
}

SB.LinkTypes.elastic = {
  needslength = true,
  build = function( l, wa, wb )
    local spring = SB.Make( "phys_spring", wa, { attach1 = nameof( l.a ), attach2 = nameof( l.b ),
      springaxis = SB.VectorString( wb ), constant = l.p.constant or 500, damping = l.p.damping or 3,
      relativedamping = 0.1, length = 0 } )
    local start, finish = SB.Rope( l.a, l.b, wa, wb, l.p.width or 2 )
    return { spring, start, finish }
  end,
}

local function joinable( ent )
  return IsValid( ent ) and not ent:IsPlayer() and not ent:IsNPC() and ent:VPhysicsGetObject() ~= nil
end
SB.Joinable = joinable

-- Makes a link from points local to a and b (nil: the world). opts: group,
-- owns (b is removed with it). Returns the record, or nil and why not.
function SB.LinkLocal( ply, kind, a, b, pa, pb, ax, params, opts )
  local type_ = SB.LinkTypes[ kind ]
  if ( not type_ ) then return nil, "unknown link" end
  opts = opts or {}
  if ( a and not joinable( a ) ) or ( b and not joinable( b ) ) then return nil, "that cannot be joined" end
  if ( not a and not b and not type_.anywhere ) then return nil, "pick something that moves" end
  if ( a and a == b and not type_.same ) then return nil, "pick two different things" end
  if ( type_.needsboth and not ( a and b ) ) then return nil, "pick two things" end
  local ok, why = SB.CheckLimit( ply, type_.counts or "constraint" )
  if ( not ok ) then return nil, why end
  local l = { t = "link", kind = kind, a = a, b = b, pa = pa, pb = pb, ax = ax, p = params or {},
              owns = opts.owns, owner = SB.Owner( ply ), group = opts.group or SB.NewGroup(), ents = {} }
  local wa, wb = SB.ToWorld( a, pa ), SB.ToWorld( b, pb )
  local wax = SB.ToWorld( a, ax )
  -- a part's link is nothing without the part
  if ( type_.part and not b ) then return nil, "no part" end
  -- a direction, spring or rope without length turns the physics into nan and crashes it
  if ( type_.needsaxis and not ( ( wax - wa ):Length() > 0.5 ) ) then return nil, "no axis" end
  if ( type_.needslength and not ( ( wb - wa ):Length() > 0.5 ) ) then return nil, "too close together" end
  local built, ents = pcall( type_.build, l, wa, wb, wax, ply )
  local good = built and ents ~= nil
  if ( good ) then
    for _, e in ipairs( ents ) do
      if ( not IsValid( e ) ) then good = false end
    end
  end
  if ( not good ) then
    for _, e in ipairs( built and ents or {} ) do
      SB.Kill( e )
    end
    if ( not built ) then print( "sandbox: " .. kind .. " failed: " .. tostring( ents ) ) end
    return nil, "could not join them"
  end
  l.ents = ents
  if ( a and a:VPhysicsGetObject() ) then a:VPhysicsGetObject():Wake() end
  if ( b and b:VPhysicsGetObject() ) then b:VPhysicsGetObject():Wake() end
  return SB.Add( l )
end

-- the things joined to ent, ent itself first
function SB.Group( ent )
  local list, seen = { ent }, { [ ent:entindex() ] = true }
  local i = 1
  while ( list[ i ] ) do
    for _, l in ipairs( SB.Records ) do
      if ( l.t == "link" and not l.gone and l.a and l.b and l.kind ~= "nocollide" ) then
        local other = ( l.a == list[ i ] and l.b ) or ( l.b == list[ i ] and l.a )
        if ( other and IsValid( other ) and not seen[ other:entindex() ] ) then
          seen[ other:entindex() ] = true
          list[ #list + 1 ] = other
        end
      end
    end
    i = i + 1
  end
  return list
end

-- the same from world points; axis: a world direction
function SB.Link( ply, kind, a, b, wa, wb, axis, params, opts )
  wb = wb or wa
  local tip = wa + ( axis or Vector( 0, 0, 1 ) ) * 64
  return SB.LinkLocal( ply, kind, a, b, SB.ToLocal( a, wa ), SB.ToLocal( b, wb ), SB.ToLocal( a, tip ), params, opts )
end

-- removes the links of the given kinds (nil: all) on ent. Returns how many.
function SB.Unlink( ent, kinds )
  SB.Sweep()
  local n = 0
  for _, l in ipairs( SB.Records ) do
    if ( l.t == "link" and ( l.a == ent or l.b == ent ) and ( not kinds or kinds[ l.kind ] ) ) then
      SB.Remove( l )
      n = n + 1
    end
  end
  SB.Sweep()
  return n
end
