-- Thrusters, wheels, buttons, balloons, hoverballs, dynamite, lights and trails
-- (server). Each is a link record; what it places is an "obj" record joined to
-- the target.
-- The behaviour follows gmod's gamemodes/sandbox/entities/entities/gmod_{thruster,
-- wheel,button,balloon,hoverball,dynamite,light}.lua, Facepunch/garrysmod,
-- commit 48bccb3, done with the engine's own entities.

require( "hook" )
require( "concommand" )

SB = SB or {}

local function phys( ent )
  return IsValid( ent ) and ent:VPhysicsGetObject() or nil
end

local function angles( dir )
  local a = QAngle()
  mathlib.VectorAngles( dir, a )
  return a
end

-- where to put a part on the surface a trace hit, and which way up
function SB.Placement( info, tr )
  local n = tr.normal
  local pos = tr.endpos + n * info.out
  local ang
  if ( info.axle == "x" ) then
    ang = angles( n )
  elseif ( info.axle == "y" ) then
    if ( math.abs( n.z ) > 0.9 ) then ang = QAngle( 0, 0, n.z > 0 and 90 or -90 )
    else ang = QAngle( 0, angles( n ).y - 90, 0 ) end
  else
    ang = angles( n )
    ang = QAngle( ang.x + 90, ang.y, 0 )
  end
  return pos, ang
end

local function weld( l, pos, nocollide )
  if ( not l.a ) then return nil end
  return SB.Make( "phys_constraint", pos, { attach1 = SB.Name( l.a ), attach2 = SB.Name( l.b ),
                                            spawnflags = nocollide and 1 or 0 } )
end

-- held in place where there is nothing to weld to
local function weldorfreeze( l, pos )
  if ( l.a ) then return { weld( l, pos, true ) } end
  local p = phys( l.b )
  if ( p ) then p:EnableMotion( false ) end
  return {}
end

local function totalmass( ent )
  local mass = 0
  for _, e in ipairs( SB.Group( ent ) ) do
    local p = phys( e )
    if ( p ) then mass = mass + p:GetMass() end
  end
  return mass
end

local function input( ent, name, value )
  if ( IsValid( ent ) ) then ent:AcceptInput( name, NULL, NULL, 0, value ) end
end

local types = SB.LinkTypes

types.thruster = {
  part = true,
  needsaxis = true,
  counts = "attachment",
  build = function( l, wa, wb, wax )
    if ( not l.a ) then return nil end
    local joint = weld( l, wa, true )
    local mass = totalmass( l.a ) + phys( l.b ):GetMass()
    local thruster = SB.Make( "phys_thruster", wa,
      { attach1 = SB.Name( l.a ), force = ( l.p.force or 900 ) * mass, forcetime = 0,
        spawnflags = 2 + 4 + 8 }, angles( wax - wa ) )
    l.device = thruster
    l.set = function( on ) input( thruster, on and "Activate" or "Deactivate" ) end
    l.onremove = function() l.set( false ) end
    return { joint, thruster }
  end,
}

types.wheel = {
  part = true,
  needsaxis = true,
  counts = "attachment",
  build = function( l, wa, wb, wax )
    if ( not l.a ) then return nil end
    local axis = wax - wa
    axis = axis / axis:Length()
    -- the same way round on both sides of a thing: by its own directions
    local own = SB.ToLocal( l.a, l.a:GetAbsOrigin() + axis )
    local ax, ay, az = math.abs( own.x ), math.abs( own.y ), math.abs( own.z )
    local main = ( ay >= ax and ay >= az and own.y ) or ( ax >= az and own.x ) or own.z
    if ( main < 0 ) then axis = -axis end
    if ( l.p.reverse == "1" ) then axis = -axis end
    local hinge = SB.Make( "phys_hinge", wb, { attach1 = SB.Name( l.b ), attach2 = SB.Name( l.a ),
      hingeaxis = SB.VectorString( wb + axis * 64 ), spawnflags = 1 } )
    local torque = SB.Make( "phys_torque", wb, { attach1 = SB.Name( l.b ), force = l.p.torque or 3000,
      forcetime = 0, axis = SB.VectorString( wb + axis * 64 ), spawnflags = 8 } )
    local forward, back = false, false
    local function run()
      input( torque, "Deactivate" )
      local way = ( forward and 1 or 0 ) - ( back and 1 or 0 )
      if ( way == 0 ) then return end
      input( torque, "Activate" )
      if ( way < 0 ) then input( torque, "scale", -1 ) end
      phys( l.b ):Wake()
    end
    l.device = torque
    l.set = function( on, backwards )
      if ( backwards ) then back = on else forward = on end
      if ( IsValid( l.b ) ) then run() end
    end
    l.onremove = function() input( torque, "Deactivate" ) end
    return { hinge, torque }
  end,
}

types.button = {
  part = true,
  counts = "attachment",
  build = function( l, wa ) return weldorfreeze( l, wa ) end,
}

types.dynamite = {
  part = true,
  counts = "attachment",
  build = function( l, wa ) return weldorfreeze( l, wa ) end,
}

types.light = {
  part = true,
  counts = "attachment",
  build = function( l, wa )
    local ents = weldorfreeze( l, wa )
    local c = SBFind( SBLists.colors, l.p.color or "white" ) or SBLists.colors[ 1 ]
    local light = SB.Make( "light_dynamic", l.b:WorldSpaceCenter(),
      { _light = c.rgb[ 1 ] .. " " .. c.rgb[ 2 ] .. " " .. c.rgb[ 3 ] .. " 255", distance = l.p.distance or 256,
        brightness = l.p.brightness or 2, style = 0, spawnflags = 0 }, nil, l.b )
    ents[ #ents + 1 ] = light
    return ents
  end,
}

types.trail = {
  counts = "trail",
  build = function( l, wa )
    if ( not l.a or l.b ) then return nil end
    local c = SBFind( SBLists.colors, l.p.color or "blue" ) or SBLists.colors[ 1 ]
    local width = l.p.width or 16
    local trail = SB.Precaching( function()
      return SB.Make( "env_spritetrail", wa, { spritename = "sprites/laserbeam.vmt", lifetime = l.p.life or 2,
        startwidth = width, endwidth = 1, rendermode = 5, renderamt = 255,
        rendercolor = c.rgb[ 1 ] .. " " .. c.rgb[ 2 ] .. " " .. c.rgb[ 3 ] }, nil, l.a )
    end )
    return { trail }
  end,
}

-- balloons and hoverballs are moved in Think
local floating = {}

types.balloon = {
  part = true,
  needslength = true,
  counts = "attachment",
  build = function( l, wa, wb )
    local p = phys( l.b )
    p:SetMass( l.p.lift or 60 )
    p:EnableGravity( false )
    SB.Paint( l.b, l.p.color or "red", 255 )
    local con = SB.Make( "phys_lengthconstraint", wa,
      { attach1 = l.a and SB.Name( l.a ) or "", attach2 = SB.Name( l.b ), attachpoint = SB.VectorString( wb ),
        addlength = math.max( 0, ( l.p.length or 64 ) - ( wb - wa ):Length() ) } )
    local start, finish = SB.Rope( l.a, l.b, wa, wb, 1 )
    floating[ l ] = true
    return { con, start, finish }
  end,
}

types.hover = {
  part = true,
  counts = "attachment",
  build = function( l, wa, wb )
    local p = phys( l.b )
    p:EnableGravity( false )
    l.z = l.p.z or ( wb.z + ( l.p.height or 0 ) )
    floating[ l ] = true
    if ( l.a ) then return { weld( l, wa, true ) } end
    return {}
  end,
}

local function float( l, dt )
  local p = phys( l.b )
  if ( not p ) then return end
  if ( l.kind == "balloon" ) then
    if ( p:GetVelocity().z < 80 ) then p:ApplyForceCenter( Vector( 0, 0, p:GetMass() * 900 * dt ) ) end
    return
  end
  local speed = math.min( math.max( ( l.z - l.b:GetAbsOrigin().z ) * 4, -150 ), 150 )
  local v = p:GetVelocity()
  p:Wake()
  p:SetVelocity( Vector( v.x * 0.9, v.y * 0.9, speed ) )
  local a = phys( l.a )
  if ( a and a:IsMotionEnabled() ) then
    local va = a:GetVelocity()
    a:Wake()
    a:SetVelocity( Vector( va.x * 0.9, va.y * 0.9, speed ) )
  end
end

local last, swept = 0, 0
hook.add( "Think", "sb_float", function()
  local now = gpGlobals.curtime()
  -- parts of things that broke or died go with them
  if ( now >= swept + 1 or now < swept ) then
    swept = now
    local ok, err = pcall( SB.Sweep )
    if ( not ok ) then print( "sandbox: sweep: " .. tostring( err ) ) end
  end
  if ( now >= last and now - last < 0.05 ) then return end
  local dt = math.min( math.max( now - last, 0 ), 0.1 )
  last = now
  for l in pairs( floating ) do
    if ( l.gone or not IsValid( l.b ) ) then
      floating[ l ] = nil
    else
      local ok, err = pcall( float, l, dt )
      if ( not ok ) then
        print( "sandbox: float: " .. tostring( err ) )
        floating[ l ] = nil
      end
    end
  end
end )

local function explode( l, ply )
  if ( l.gone or not IsValid( l.b ) ) then return end
  local pos, damage = l.b:WorldSpaceCenter(), l.p.damage or 150
  local object = SB.RecordOf( l.b )
  if ( object ) then SB.Remove( object ) end
  SB.Remove( l )
  local boom = SB.Make( "env_explosion", pos, { iMagnitude = math.floor( damage ) } )
  if ( IsValid( boom ) ) then
    if ( IsValid( ply ) ) then boom:SetOwnerEntity( ply ) end
    boom:AcceptInput( "Explode", ply or NULL, NULL, 0 )
  end
end

-- what the keys, the menu and buttons do to a player's things
-- name: thrust, wheelfwd, wheelback (on: true, false, or nil to toggle),
-- dynamite, hoverup, hoverdown. Returns ok, message.
function SB.Power( ply, name, on )
  SB.Sweep()
  local owner = SB.Owner( ply )
  local kind = ( name == "thrust" and "thruster" ) or ( ( name == "wheelfwd" or name == "wheelback" ) and "wheel" )
            or ( name == "dynamite" and "dynamite" ) or ( ( name == "hoverup" or name == "hoverdown" ) and "hover" )
  if ( not kind ) then return false, "unknown control" end
  local mine = {}
  for _, l in ipairs( SB.Records ) do
    if ( l.t == "link" and l.kind == kind and l.owner == owner ) then mine[ #mine + 1 ] = l end
  end
  if ( #mine == 0 ) then return false, "you have no " .. kind end
  local st = SB.State( ply )
  st.power = st.power or {}
  if ( on == nil ) then on = not st.power[ name ] end
  st.power[ name ] = on
  for _, l in ipairs( mine ) do
    if ( kind == "thruster" ) then l.set( on )
    elseif ( kind == "wheel" ) then l.set( on, name == "wheelback" )
    elseif ( kind == "hover" ) then
      if ( on ) then l.z = l.z + ( name == "hoverup" and 32 or -32 ) end
    elseif ( on ) then explode( l, ply ) end
  end
  return true, #mine .. " " .. kind .. ( ( kind == "thruster" or kind == "wheel" ) and ( on and " on" or " off" ) or "" )
end

-- menu: every one toggles
SB.AddAction( "power", function( ply, args )
  local name = args[ 1 ]
  if ( name == "hoverup" or name == "hoverdown" or name == "dynamite" ) then return SB.Power( ply, name, true ) end
  return SB.Power( ply, name )
end )

-- keys: bind a key to these
local function command( name, control, on )
  concommand.Create( name, function( ply )
    if ( IsValid( ply ) ) then SB.Power( ply, control, on ) end
  end, "Sandbox control, for a key" )
end
command( "+sb_thrust", "thrust", true )
command( "-sb_thrust", "thrust", false )
command( "+sb_wheel_fwd", "wheelfwd", true )
command( "-sb_wheel_fwd", "wheelfwd", false )
command( "+sb_wheel_back", "wheelback", true )
command( "-sb_wheel_back", "wheelback", false )
command( "sb_dynamite", "dynamite", true )
command( "sb_hover_up", "hoverup", true )
command( "sb_hover_down", "hoverdown", true )
command( "sb_thrust_toggle", "thrust", nil )
command( "sb_wheel_toggle", "wheelfwd", nil )

-- pressing E on a button (entities/sb_button)
function SB.PressButton( ent, ply )
  if ( not IsValid( ply ) or not ply:IsPlayer() ) then return end
  for _, l in ipairs( SB.Records ) do
    if ( l.t == "link" and l.kind == "button" and l.b == ent and not l.gone ) then
      local owner = UTIL.PlayerByIndex( l.owner )
      if ( not IsValid( owner ) ) then owner = ply end
      local target = l.p.target or "thrust"
      local ok, message = SB.Power( owner, target, ( target == "dynamite" ) or nil )
      if ( message ) then UTIL.ClientPrint( ply, 4, message ) end
      return ok
    end
  end
end

-- a tool that places a part: the object and its link, one undo
function SB.PlacePart( ply, tr, cat, kind, model, params, opts )
  opts = opts or {}
  local target = SB.Target( tr )
  if ( not target ) then return false, "that cannot be used" end
  local info = SB.Entry( cat, model )
  if ( not info ) then return false, "unknown model" end
  if ( opts.needstarget and not target.ent ) then return false, "put it on a thing, not the world" end
  local pos, ang = SB.Placement( info, tr )
  local group = SB.NewGroup()
  local r, why = SB.SpawnObject( ply, cat, model, pos, ang, { group = group } )
  if ( not r ) then return false, why end
  local direction = opts.direction or target.normal
  local l, lwhy = SB.Link( ply, kind, target.ent, r.ent, target.pos, pos, direction, params,
                           { group = group, owns = opts.owns ~= false } )
  if ( not l ) then
    SB.Remove( r )
    return false, lwhy
  end
  return true, nil, l
end

-- the ghost of a part
function SB.PartPreview( cat, tr, model )
  local info = SB.Entry( cat, model )
  if ( not info or not SB.Target( tr ) ) then return nil end
  local pos, ang = SB.Placement( info, tr )
  return info.model, pos, ang
end
