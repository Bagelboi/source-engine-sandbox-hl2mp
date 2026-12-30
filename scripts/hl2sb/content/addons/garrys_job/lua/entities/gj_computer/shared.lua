-- A computer: +use opens the code editor. The client notices the key itself
-- (lua/game/client/gj_editor.lua), the server only has to make it solid.

ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"
ENT.PrintName = "Garry's Job: computer"

local SOLID_VPHYSICS = 6

function ENT:Initialize()
  if ( _CLIENT or not GJ or not GJ.SetupProp ) then return end
  GJ.SetupProp( self, GJ_CONFIG.computer.models, SOLID_VPHYSICS )
end

function ENT:Use( activator )
end
