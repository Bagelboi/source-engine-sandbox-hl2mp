include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("drag_held", "the citizen is held: no movement of its own", function()
  return IsValid(FT.npc) and FT.npc:GetMoveType() == 0, FT.npc:GetMoveType()
end)
-- look up: it has to come along
ply:SnapEyeAngles(QAngle(-30, 60, 0))
T.done("features_held")
