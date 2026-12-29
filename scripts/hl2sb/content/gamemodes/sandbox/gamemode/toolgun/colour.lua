-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/colour.lua,
-- Facepunch/garrysmod, commit 48bccb3.

-- a thing the tools may change: not players or the world
local function target( tr )
  local ent = tr.m_pEnt
  if ( not IsValid( ent ) or ent:entindex() == 0 or ent:IsPlayer() ) then return nil end
  return ent
end

-- color: an id of SBLists.colors. Kept on the entity for saving.
function SB.Paint( ent, color, alpha )
  local c = SBFind( SBLists.colors, color )
  if ( not c ) then return false end
  alpha = math.floor( math.min( math.max( tonumber( alpha ) or 255, 40 ), 255 ) )
  ent:KeyValue( "rendermode", alpha < 255 and "1" or "0" )
  ent:SetRenderColor( c.rgb[ 1 ], c.rgb[ 2 ], c.rgb[ 3 ], alpha )
  ent.sb_color, ent.sb_alpha = color, alpha
  return true
end

SB.Tools.colour = {
  left = function( ply, tr, cfg )
    local ent = target( tr )
    return ent ~= nil and SB.Paint( ent, cfg.color, cfg.alpha )
  end,
  right = function( ply, tr )
    local ent = target( tr )
    return ent ~= nil and SB.Paint( ent, "white", 255 )
  end,
}
