-- A see-through preview of what the tool gun would place (server). A tool that
-- places something has preview( ply, tr, cfg ) -> model, position, angles.
-- The idea is gmod's: gamemodes/sandbox/entities/weapons/gmod_tool/ghostentity.lua,
-- Facepunch/garrysmod, commit 48bccb3.

require( "hook" )

SB = SB or {}
local ghosts = {}   -- by player index
local next_ = 0

local function drop( i )
  if ( ghosts[ i ] ) then SB.Kill( ghosts[ i ].ent ) end
  ghosts[ i ] = nil
end

local function show( i, model, pos, ang )
  local g = ghosts[ i ]
  if ( g and ( not IsValid( g.ent ) or g.model ~= model ) ) then
    drop( i )
    g = nil
  end
  if ( not g ) then
    local ent = SB.Precaching( function()
      _R.CBaseEntity.PrecacheModel( model )
      -- _override: plain prop_dynamic deletes itself for models with prop data
      return SB.Make( "prop_dynamic_override", pos, { model = model, solid = 0, rendermode = 1, renderamt = 120,
                                             disableshadows = 1 }, ang )
    end )
    if ( not IsValid( ent ) ) then return end
    ent:SetRenderColor( 180, 220, 255, 120 )
    ghosts[ i ] = { ent = ent, model = model }
    return
  end
  g.ent:SetAbsOrigin( pos )
  g.ent:SetAbsAngles( ang )
end

function SB.UpdateGhost( ply )
  local i = ply:entindex()
  local weapon = ply:IsAlive() and ply:GetActiveWeapon()
  if ( not IsValid( weapon ) or weapon:GetClassname() ~= "weapon_toolgun" ) then return drop( i ) end
  local st = SB.State( ply )
  local tool = SB.Tools[ st.tool ]
  if ( not tool or not tool.preview ) then return drop( i ) end
  local tr = SB.EyeTrace( ply )
  if ( not tr ) then return drop( i ) end
  local model, pos, ang = tool.preview( ply, tr, SB.Config( ply, st.tool ) )
  if ( not model ) then return drop( i ) end
  show( i, model, pos, ang )
end

function SB.GhostOf( ply )
  local g = ghosts[ ply:entindex() ]
  return g and g.ent
end

hook.add( "Think", "sb_ghost", function()
  local now = gpGlobals.curtime()
  if ( now < next_ and next_ - now < 1 ) then return end
  next_ = now + 0.05
  for i = 1, gpGlobals.maxClients() do
    local ply = UTIL.PlayerByIndex( i )
    if ( IsValid( ply ) ) then
      local ok, err = pcall( SB.UpdateGhost, ply )
      if ( not ok ) then print( "sandbox: ghost: " .. tostring( err ) ) end
    else
      drop( i )
    end
  end
end )
