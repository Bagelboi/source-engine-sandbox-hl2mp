-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/duplicator.lua,
-- Facepunch/garrysmod, commit 48bccb3.

-- the thing aimed at and all joined to it, as a snapshot with its own anchor
local function copy( ply, ent )
  local inside = {}
  for _, e in ipairs( SB.Group( ent ) ) do inside[ e:entindex() ] = true end
  local low
  local snap = SB.Snapshot( function( r )
    if ( not inside[ r.ent:entindex() ] ) then return false end
    local z = r.ent:GetAbsOrigin().z + r.ent:WorldAlignMins().z
    low = low and math.min( low, z ) or z
    return true
  end )
  if ( #snap.objs == 0 ) then return nil end
  local at = ent:GetAbsOrigin()
  snap.from = Vector( at.x, at.y, low )
  snap.yaw = ply:EyeAngles().y
  return snap
end

local function move( ply, tr, snap )
  return { from = snap.from, to = tr.endpos + Vector( 0, 0, 2 ), yaw = ply:EyeAngles().y - snap.yaw }
end

SB.Tools.duplicator = {
  right = function( ply, tr )
    local ent = tr.m_pEnt
    if ( not IsValid( ent ) or ent:entindex() == 0 or not SB.RecordOf( ent ) ) then
      return false, "only what was spawned can be copied"
    end
    local snap = copy( ply, ent )
    if ( not snap ) then return false end
    SB.State( ply ).dupe = snap
    return true, "copied " .. #snap.objs .. " things"
  end,
  left = function( ply, tr )
    local snap = SB.State( ply ).dupe
    if ( not snap ) then return false, "copy something first (right click)" end
    local made, failed = SB.Restore( ply, snap, move( ply, tr, snap ) )
    return made > 0, "pasted " .. made .. ( failed > 0 and ( ", " .. failed .. " could not be" ) or "" )
  end,
  preview = function( ply, tr )
    local snap = SB.State( ply ).dupe
    local o = snap and snap.objs[ 1 ]
    local info = o and SB.Entry( o.cat, o.id )
    if ( not info or not info.model ) then return nil end
    local m = move( ply, tr, snap )
    return info.model, SB.Moved( o.pos, m ), QAngle( o.ang.x, o.ang.y + m.yaw, o.ang.z )
  end,
}
