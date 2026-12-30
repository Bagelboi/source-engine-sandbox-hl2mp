-- A chair that players and interviewers can sit in. See lua/game/server/gj_seats.lua.

ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"
ENT.PrintName = "Garry's Job: seat"

local SOLID_VPHYSICS = 6

function ENT:Initialize()
  if ( _CLIENT or not GJ or not GJ.SetupProp ) then return end
  GJ.SetupProp( self, GJ_CONFIG.seat.models, SOLID_VPHYSICS )
  GJ.SeatAdd( self )
end

function ENT:Use( activator )
  if ( _CLIENT or not GJ or not GJ.SeatUse ) then return end
  GJ.SeatUse( self, activator )
end

function ENT:OnRemove()
  if ( _CLIENT or not GJ or GJ.closing or not GJ.SeatRemoved ) then return end
  GJ.SeatRemoved( self )
end
