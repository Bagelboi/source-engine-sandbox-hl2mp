-- Garry's Job (server): seats. A player sits in an invisible prisoner pod made
-- at the chair, an NPC plays a sitting sequence there.

require( "hook" )

GJ = GJ or {}
GJ.Seats = GJ.Seats or {}

local NOT_SOLID = 4

-- which way the front of the chair's model is, against its angle
local function modelYaw( ent )
  return GJ_CONFIG.seat.model_yaw[ tostring( ent:GetModelName() ):lower() ] or 0
end

-- puts an entity that does not move on whatever is below it
function GJ.Settle( ent )
  local origin = ent:GetAbsOrigin()
  local tr = trace_t()
  UTIL.TraceLine( origin + Vector( 0, 0, 4 ), origin - Vector( 0, 0, 1024 ), _E.MASK.SOLID, ent, 0, tr )
  if ( tr.startsolid or tr.fraction >= 1 ) then return end
  ent:Teleport( Vector( origin.x, origin.y, tr.endpos.z - ent:WorldAlignMins().z ), ent:GetAbsAngles(),
                Vector( 0, 0, 0 ) )
end

function GJ.SeatAdd( ent )
  GJ.Seats[ #GJ.Seats + 1 ] = { ent = ent }
  -- after it has been put in place: down onto the floor, the spawn menu leaves
  -- it in the air, and its front towards whoever spawned it
  GJ.After( 0.1, function()
    if ( not IsValid( ent ) ) then return end
    local yaw = ent:GetAbsAngles().y + 180 - modelYaw( ent )
    ent:Teleport( ent:GetAbsOrigin(), QAngle( 0, yaw, 0 ), Vector( 0, 0, 0 ) )
    GJ.Settle( ent )
  end )
end

local function seatOf( ent )
  for _, seat in ipairs( GJ.Seats ) do
    if ( IsValid( seat.ent ) and seat.ent == ent ) then return seat end
  end
  return nil
end

-- the floor below the chair's middle, the way a sitter faces and that yaw
function GJ.SeatPoint( seat )
  local ent = seat.ent
  local origin, mins, maxs = ent:GetAbsOrigin(), ent:WorldAlignMins(), ent:WorldAlignMaxs()
  local angle = ent:GetAbsAngles().y
  -- not every chair model has its origin in the middle
  local x, y = ( mins.x + maxs.x ) / 2, ( mins.y + maxs.y ) / 2
  local floor = origin + UTIL.YawToVector( angle ) * x + UTIL.YawToVector( angle + 90 ) * y
  floor.z = origin.z + mins.z
  local yaw = angle + modelYaw( ent )
  return floor, UTIL.YawToVector( yaw ), yaw
end

function GJ.SeatFree( seat )
  return IsValid( seat.ent ) and seat.player == nil and seat.npc == nil
end

-- the nearest free seat within radius of pos
function GJ.SeatFind( pos, radius )
  local best, bestdist
  for _, seat in ipairs( GJ.Seats ) do
    if ( GJ.SeatFree( seat ) ) then
      local dist = seat.ent:GetAbsOrigin():DistTo( pos )
      if ( dist <= radius and ( not bestdist or dist < bestdist ) ) then best, bestdist = seat, dist end
    end
  end
  return best
end

local function release( seat )
  local ply, pod = seat.player, seat.pod
  seat.player, seat.pod = nil, nil
  if ( ply ~= nil and IsValid( ply ) ) then
    -- only out of our own pod
    if ( IsValid( pod ) and ply:IsInAVehicle() and ply:GetVehicleEntity() == pod ) then ply:LeaveVehicle() end
    if ( ply:IsAlive() and not ply:IsInAVehicle() and seat.back ) then
      ply:SetAbsOrigin( seat.back )
      ply:SetAbsVelocity( Vector( 0, 0, 0 ) )
    end
  end
  if ( IsValid( pod ) ) then UTIL.Remove( pod ) end
end

local function makePod( seat )
  local cfg = GJ_CONFIG.seat
  if ( not filesystem.FileExists( cfg.pod_model, "GAME" ) ) then return nil end
  local base = _R.CBaseEntity
  local allowed = base.IsPrecacheAllowed()
  base.SetAllowPrecache( true )
  local ok, pod = pcall( function()
    base.PrecacheModel( cfg.pod_model )
    local ent = CreateEntityByName( "prop_vehicle_prisoner_pod" )
    if ( not IsValid( ent ) ) then return nil end
    local floor, forward, yaw = GJ.SeatPoint( seat )
    ent:KeyValue( "model", cfg.pod_model )
    ent:KeyValue( "vehiclescript", cfg.pod_script )
    ent:KeyValue( "rendermode", 1 )          -- with alpha 0: there, but not seen
    ent:SetModel( cfg.pod_model )
    ent:SetAbsOrigin( floor )
    -- this pod's eyes look along its +X
    ent:SetAbsAngles( QAngle( 0, yaw, 0 ) )
    ent:DispatchSpawn()
    if ( not IsValid( ent ) ) then return nil end
    ent:Activate()
    ent:SetRenderColor( 255, 255, 255, 0 )
    ent:AddSolidFlags( NOT_SOLID )
    local phys = ent:VPhysicsGetObject()
    if ( phys ) then phys:EnableMotion( false ) end
    return ent
  end )
  base.SetAllowPrecache( allowed )
  if ( not ok ) then GJ.Log( "seat pod: " .. tostring( pod ) ) return nil end
  return pod
end

local function enter( seat )
  local ply, pod = seat.player, seat.pod
  if ( ply == nil or not IsValid( ply ) or not ply:IsAlive() or not IsValid( pod ) or ply:IsInAVehicle() ) then
    release( seat )
    return
  end
  -- move the pod so that its eye point is where a seated person's eyes are
  local floor = GJ.SeatPoint( seat )
  local eyes, ang = Vector(), QAngle()
  local index = pod:LookupAttachment( "vehicle_driver_eyes" )
  if ( index > 0 and pod:GetAttachment( index, eyes, ang ) ) then
    local want = floor + Vector( 0, 0, GJ_CONFIG.seat.eye_height )
    pod:SetAbsOrigin( pod:GetAbsOrigin() + ( want - eyes ) )
  end
  pod:AcceptInput( "EnterVehicleImmediate", ply, ply, 0 )
  seat.entered = gpGlobals.curtime()
  -- relative to the pod
  ply:SnapEyeAngles( QAngle( 0, 0, 0 ) )
end

function GJ.SeatUse( ent, ply )
  local seat = seatOf( ent )
  if ( not seat or not IsValid( ply ) or not ply:IsPlayer() or not ply:IsAlive() or ply:IsInAVehicle() ) then return end
  if ( not GJ.SeatFree( seat ) ) then return end
  for _, other in ipairs( GJ.Seats ) do
    if ( other.player ~= nil and other.player == ply ) then return end
  end
  local pod = makePod( seat )
  if ( not pod ) then UTIL.ClientPrint( ply, 4, "cannot sit: no prisoner pod in this game" ) return end
  seat.player, seat.pod, seat.back = ply, pod, ply:GetAbsOrigin()
  seat.entered = nil
  -- later, or the same press of +use would let the player out again
  GJ.After( 0.2, function() enter( seat ) end )
end

-- from the chair's OnRemove
function GJ.SeatRemoved( ent )
  for i = #GJ.Seats, 1, -1 do
    local seat = GJ.Seats[ i ]
    if ( seat.ent == ent ) then
      table.remove( GJ.Seats, i )
      release( seat )
      if ( GJ.NPCSeatGone ) then GJ.NPCSeatGone( seat ) end
    end
  end
end

-- whether a sitting player got up, or cannot sit any longer
local function think()
  for _, seat in ipairs( GJ.Seats ) do
    local ply = seat.player
    if ( ply ~= nil ) then
      if ( not IsValid( ply ) or not ply:IsAlive() or not IsValid( seat.pod ) ) then
        release( seat )
      elseif ( seat.entered and gpGlobals.curtime() > seat.entered + 0.3 and
               ( not ply:IsInAVehicle() or ply:GetVehicleEntity() ~= seat.pod ) ) then
        release( seat )                  -- got up
      end
    end
  end
end

hook.add( "Think", "garrys_job_seats", function() GJ.Safe( think ) end )

hook.add( "ClientDisconnected", "garrys_job_seats", function( ply )
  for _, seat in ipairs( GJ.Seats ) do
    if ( seat.player ~= nil and seat.player == ply ) then GJ.Safe( release, seat ) end
  end
end )
