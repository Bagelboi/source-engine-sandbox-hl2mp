-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/remover.lua,
-- Facepunch/garrysmod, commit 48bccb3.

local function removable( ent )
  if ( not IsValid( ent ) or ent:entindex() == 0 or ent:IsPlayer() ) then return false end
  if ( SB.RecordOf( ent ) ) then return true end
  local class = ent:GetClassname()
  return ent:IsNPC() or class:find( "^prop_physics" ) ~= nil or class == "prop_ragdoll"
end

SB.Tools.remover = {
  left = function( ply, tr )
    local ent = tr.m_pEnt
    -- effects have nothing to trace against: by their origin, if it is not
    -- behind what was hit
    local effect = sbox.FindEffect( ply )
    local from = ply:Weapon_ShootPosition()
    if ( IsValid( effect ) and ( effect:GetAbsOrigin() - from ):Length() <= ( tr.endpos - from ):Length() + 64 ) then
      ent = effect
    end
    if ( not removable( ent ) ) then return false end
    SB.Unlink( ent )
    local r = SB.RecordOf( ent )
    if ( r ) then SB.Remove( r ) else UTIL.Remove( ent ) end
    SB.Sweep()
    return true
  end,
  right = function( ply, tr )
    local ent = tr.m_pEnt
    if ( not IsValid( ent ) or ent:entindex() == 0 ) then return false end
    local n = SB.Unlink( ent )
    return n > 0, n .. " removed"
  end,
}
