-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/physprop.lua,
-- Facepunch/garrysmod, commit 48bccb3.

local function physics( tr )
  local ent = tr.m_pEnt
  if ( not IsValid( ent ) or ent:entindex() == 0 or not SB.Joinable( ent ) ) then return nil end
  return ent:VPhysicsGetObject(), ent
end

SB.Tools.physprop = {
  left = function( ply, tr, cfg )
    local phys, ent = physics( tr )
    if ( not phys ) then return false end
    phys:EnableGravity( cfg.gravity == "1" )
    if ( cfg.mass > 0 ) then
      phys:SetMass( cfg.mass )
      ent.sb_mass = cfg.mass
    end
    phys:Wake()
    phys:EnableMotion( cfg.freeze ~= "1" )
    return true
  end,
  right = function( ply, tr )
    local phys = physics( tr )
    if ( not phys ) then return false end
    phys:EnableMotion( true )
    phys:Wake()
    return true
  end,
  reload = function( ply, tr )
    local phys = physics( tr )
    if ( not phys ) then return false end
    phys:EnableMotion( true )
    phys:EnableGravity( true )
    phys:Wake()
    return true
  end,
}
