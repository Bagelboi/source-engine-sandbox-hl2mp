-- The button the Button tool places: using it (E) switches the owner's
-- thrusters, wheels or dynamite (gamemode/powered.lua).

ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"
ENT.Spawnable = false

function ENT:Initialize()
  self:VPhysicsInitNormal( 6, 0, false )
end

function ENT:Use( pActivator )
  local now = gpGlobals.curtime()
  if ( now < ( self.nextUse or 0 ) and self.nextUse - now < 1 ) then return end
  self.nextUse = now + 0.3
  if ( SB and SB.PressButton ) then SB.PressButton( self, pActivator ) end
end
