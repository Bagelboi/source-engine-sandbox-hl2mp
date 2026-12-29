-- Example scripted entity: a melon that jumps when it is touched.
--   sv_cheats 1
--   ent_create sent_example
-- Edit and reload the map, nothing to compile.

ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"

local MODEL = "models/props_junk/watermelon01.mdl"
local JUMP  = 300   -- upward speed

local SOLID_VPHYSICS = 6

-- server only: clients get the model from the server
function ENT:Initialize()
  if ( _CLIENT ) then return end

  local allowPrecache = self.IsPrecacheAllowed()
  self.SetAllowPrecache( true )
  self.PrecacheModel( MODEL )
  self:SetModel( MODEL )
  self.SetAllowPrecache( allowPrecache )

  self.physics = self:VPhysicsInitNormal( SOLID_VPHYSICS, 0, false )
  self.touches = 0
end

function ENT:Touch( pOther )
  if ( _CLIENT or not pOther:IsPlayer() ) then return end
  if ( gpGlobals.curtime() < ( self.nextJump or 0 ) ) then return end
  self.nextJump = gpGlobals.curtime() + 1
  self.touches = self.touches + 1

  local physics = self:VPhysicsGetObject()
  if ( physics ) then
    physics:Wake()
    physics:SetVelocity( Vector( 0, 0, JUMP ) )
  end
end
