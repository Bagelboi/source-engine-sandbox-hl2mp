-- about a second after powered.lua and "+sb_thrust" (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("thrust_key", "the crate rose while +sb_thrust was held", function()
  local rise = PT.lift:GetAbsOrigin().z - PT.liftz
  return rise > 50, rise
end)
T.ok("wheel_turns", "the powered wheel turned", function()
  -- its spin, not its angle: a wheel that has gone round can be back near where it began
  local a = PT.wheel:GetAbsAngles()
  local d = (Vector(a.x, a.y, a.z) - PT.wheelAngles):Length()
  local _, spin = PT.wheel:GetVelocity()
  return spin:Length() > 45, spin:Length() .. " deg/s, angle changed " .. d
end)
T.ok("balloon_lifts", "the balloon lifted the melon", function()
  -- only the balloon's lift can carry both up: without it the melon stays on the ground
  local z = PT.melon:GetAbsOrigin().z - PT.meltonz
  local b = PT.balloon:GetAbsOrigin().z - PT.balloonz
  return z > 30 and b > 40, z .. " " .. b
end)
T.ok("hover_holds", "the hoverball holds the melon up", function()
  local z = PT.hover:GetAbsOrigin().z - PT.at(0, 0, 0).z
  return math.abs(z - 150) < 40, z
end)
T.ok("ghost", "the thruster tool shows a ghost", function()
  return IsValid(SB.GhostOf(ply)) and SB.GhostOf(ply):GetClassname() == "prop_dynamic", tostring(SB.GhostOf(ply))
end)
SB.Cleanup()
SB.State(ply).tool = "weld"
T.done("powered_after")
