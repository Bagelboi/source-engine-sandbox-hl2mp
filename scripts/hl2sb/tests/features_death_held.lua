include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
T.ok("drag_after_removed", "the gun picks up the next one", function()
  return FT.npc:GetMoveType() == 0, FT.npc:GetMoveType()
end)
T.done("features_death_held")
