-- A computer: +use opens the code editor (lua/game/client/gj_editor.lua).

ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"
ENT.PrintName = "Garry's Job: computer"

local SOLID_VPHYSICS = 6

function ENT:Initialize()
  if ( _CLIENT or not GJ or not GJ.SetupProp ) then return end
  GJ.SetupProp( self, GJ_CONFIG.computer.models, SOLID_VPHYSICS )
  -- down onto what it was spawned over, once it is in its place
  local ent = self
  GJ.After( 0.1, function()
    if ( IsValid( ent ) and GJ.Settle ) then GJ.Settle( ent ) end
  end )
end

function ENT:Use( activator )
  if ( _CLIENT or not GJ or not IsValid( activator ) or not GJ.IsHost( activator ) ) then return end
  sbnet.Send( activator, "gj_editor", "" )
end
