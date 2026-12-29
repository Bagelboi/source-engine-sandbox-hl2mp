-- The animation tool. A right click takes the physics and the AI off an
-- animated model and stands it up in its default pose; its animations are then
-- picked from a list on the client (scripted_controls/animlist.lua).
-- Layer 0 is the base animation, 1 and up are overlay (gesture) layers.

require( "bit" )

local LAYERS = 16

-- someone else's things are the host's alone to change
local function mayChange( ply, ent )
  local r = SB.RecordOf( ent )
  return not r or r.owner == SB.Owner( ply ) or ply:entindex() == 1
end

-- returns the animated entity, or nil and why not
function SB.Animate( ply, ent )
  if ( not IsValid( ent ) or ent:entindex() == 0 or ent:IsPlayer() ) then return nil, "that cannot be animated" end
  if ( not mayChange( ply, ent ) ) then return nil, "that is someone else's" end
  if ( sbox.IsAnimated( ent ) ) then return ent end
  local ok, why = sbox.CanAnimate( ent )
  if ( not ok ) then return nil, why end
  ok, why = SB.CheckLimit( ply, "anim" )
  if ( not ok ) then return nil, why end

  -- a ragdoll has no facing of its own: it turns to who stands it up
  local yaw = ent:GetAbsAngles().y
  if ( ent:GetClassname() == "prop_ragdoll" ) then yaw = ply:EyeAngles().y + 180 end
  local old = SB.RecordOf( ent )
  SB.Unlink( ent )
  local new
  new, why = SB.Precaching( sbox.Animate, ent, yaw )
  if ( not new ) then return nil, why end
  -- it replaces the old one in the undo list
  if ( old ) then SB.Remove( old ) end
  new.sb_owner = SB.Owner( ply )
  SB.Add( { t = "obj", cat = "anim", id = "anim", ent = new, ents = {}, owner = new.sb_owner,
            group = old and old.group or SB.NewGroup() } )
  SB.Sweep()
  return new
end

-- the animated entity of a menu request, if the player may change it
local function requested( ply, arg )
  if ( not arg or not arg:match( "^%d+$" ) ) then return nil end
  local index = tonumber( arg )
  for _, r in ipairs( SB.Records ) do
    if ( not r.gone and r.cat == "anim" and IsValid( r.ent ) and r.ent:entindex() == index ) then
      if ( mayChange( ply, r.ent ) ) then return r.ent end
    end
  end
end

local function whole( arg )
  if ( arg and arg:match( "^%-?%d+$" ) ) then return tonumber( arg ) end
end

-- "anim <entity> <layer> <sequence>", sequence -1 empties the layer
SB.AddAction( "anim", function( ply, args )
  local ent = requested( ply, args[ 1 ] )
  if ( not ent ) then return false, "no such animated thing of yours" end
  local layer, sequence = whole( args[ 2 ] ), whole( args[ 3 ] )
  if ( not layer or layer < 0 or layer >= LAYERS ) then return false, "no such layer" end
  if ( not sequence or sequence < -1 or sequence >= sbox.SequenceCount( ent ) ) then return false, "no such animation" end
  return sbox.SetLayer( ent, layer, sequence )
end )

SB.AddAction( "animstop", function( ply, args )
  local ent = requested( ply, args[ 1 ] )
  if ( not ent ) then return false, "no such animated thing of yours" end
  sbox.StopAll( ent )
  return true
end )

local function show( ply, ent )
  local layers = {}
  for i = 0, LAYERS - 1 do layers[ i + 1 ] = sbox.GetLayer( ent, i ) end
  sbox.ShowAnimations( ply, ent, layers )
end

SB.Tools.animate = {
  right = function( ply, tr )
    local ent, why = SB.Animate( ply, tr.m_pEnt )
    if ( not ent ) then return false, why end
    show( ply, ent )
    return true
  end,
  left = function( ply, tr )
    local ent = tr.m_pEnt
    if ( not IsValid( ent ) or ent:entindex() == 0 or not sbox.IsAnimated( ent ) ) then return false end
    if ( not mayChange( ply, ent ) ) then return false, "that is someone else's" end
    show( ply, ent )
    return true
  end,
  reload = function( ply, tr )
    local ent = tr.m_pEnt
    if ( not IsValid( ent ) or ent:entindex() == 0 or not sbox.IsAnimated( ent ) or not mayChange( ply, ent ) ) then
      return false
    end
    sbox.StopAll( ent )
    return true
  end,
}
