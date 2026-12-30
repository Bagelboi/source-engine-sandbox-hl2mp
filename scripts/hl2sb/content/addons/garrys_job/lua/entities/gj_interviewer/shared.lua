-- Interviewer NPC. A scripted entity cannot have flexes or animation layers, so
-- this one is only the invisible "brain": lua/game/server/gj_npc.lua makes an
-- sb_animated figure for it and drives that. The figure has the health.

ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"
ENT.PrintName = "Garry's Job: interviewer"

function ENT:Initialize()
  if ( _CLIENT ) then return end
  if ( GJ and GJ.NPCAdd ) then GJ.NPCAdd( self ) end
end

function ENT:OnRemove()
  if ( _CLIENT or not GJ or not GJ.NPCEntRemoved ) then return end
  GJ.NPCEntRemoved( self )
end
