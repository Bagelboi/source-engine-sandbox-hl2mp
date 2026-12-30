-- Explosive props (server): counts the damage a prop takes, then blows it up.

require( "hook" )

local NOT_SOLID = 4            -- FSOLID_NOT_SOLID
local UNBREAKABLE = 1000000

local doomed = {}              -- props to blow up at the next tick

-- A breakable prop has health of its own, and would break before ours is used
-- up. Props that cannot break have 0, which has to stay.
local function keepWhole( ent )
  if ( ent:GetHealth() > 0 ) then ent.m_iHealth = UNBREAKABLE end
end

local function propAt( tr )
  local ent = tr.m_pEnt
  if ( not IsValid( ent ) or ent:entindex() == 0 or not SB.Joinable( ent ) ) then return nil end
  if ( not ent:GetClassname():find( "^prop_physics" ) ) then return nil end
  return ent
end

local function explode( job )
  local ent = job.ent
  if ( not IsValid( ent ) ) then return end
  local pos = ent:WorldSpaceCenter()

  -- it stays until the end of the tick, and must not shield others from the blast
  ent:AddSolidFlags( NOT_SOLID )
  SB.Unlink( ent )
  local record = SB.RecordOf( ent )
  if ( record ) then SB.Remove( record ) else UTIL.Remove( ent ) end

  local boom = SB.Make( "env_explosion", pos, { iMagnitude = math.floor( job.damage ) } )
  if ( not IsValid( boom ) ) then return end
  local by = IsValid( job.attacker ) and job.attacker or NULL
  if ( by ~= NULL and by:IsPlayer() ) then boom:SetOwnerEntity( by ) end
  boom:AcceptInput( "Explode", by, NULL, 0 )
end

-- Only counts here: removing things in the middle of a hit is not safe.
hook.add( "AllowDamage", "explosive_props", function( victim, info )
  if ( not IsValid( victim ) ) then return end
  local state = victim.explosive_prop
  if ( not state ) then return end
  if ( state.doomed ) then return false end
  keepWhole( victim )
  state.health = state.health - math.max( info:GetDamage(), 0 )
  if ( state.health > 0 ) then return end
  state.doomed = true
  doomed[ #doomed + 1 ] = { ent = victim, damage = state.damage, attacker = info:GetAttacker() }
  return false
end )

hook.add( "Think", "explosive_props", function()
  if ( #doomed == 0 ) then return end
  -- props set off by these blasts go into the new list, for the next tick
  local now = doomed
  doomed = {}
  for _, job in ipairs( now ) do
    local ok, err = pcall( explode, job )
    if ( not ok ) then dbg.Warning( "explosive props: " .. tostring( err ) .. "\n" ) end
  end
  SB.Sweep()
end )

hook.add( "Initialize", "explosive_props_tool", function()
  if ( not SB or not SB.Tools ) then return end      -- another gamemode
  SB.Tools.explosive = {
    left = function( ply, tr, cfg )
      local ent = propAt( tr )
      if ( not ent ) then return false, "aim at a prop" end
      local old = ent.explosive_prop
      if ( old and old.doomed ) then return false end
      ent.explosive_prop = { health = cfg.health, damage = cfg.damage,
                             own = old and old.own or ent:GetHealth() }
      keepWhole( ent )
      return true, "health " .. cfg.health .. ", explosion " .. cfg.damage
    end,
    reload = function( ply, tr )
      local ent = propAt( tr )
      local state = ent and ent.explosive_prop
      if ( not state or state.doomed ) then return false end
      if ( state.own > 0 ) then ent.m_iHealth = state.own end
      ent.explosive_prop = nil
      return true, "no longer explosive"
    end,
  }
end )
