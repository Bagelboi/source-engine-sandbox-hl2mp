-- Interviewer NPC. A scripted entity cannot have flexes or animation layers, so
-- this one is only the invisible "brain": lua/game/server/gj_npc.lua makes an
-- sb_animated figure for it and drives that.  PENDING-LUA.md #8

ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"
ENT.PrintName = "Garry's Job: interviewer"

function ENT:Initialize()
  if ( _CLIENT ) then return end
  if ( GJ and GJ.NPCAdd ) then GJ.NPCAdd( self ) end
end
