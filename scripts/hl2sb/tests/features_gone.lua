include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
T.ok("drag_removed", "removed while held: nothing breaks", function()
  local held = FT.npc:GetMoveType() == 0
  UTIL.Remove(FT.npc)
  return held
end)
T.done("features_gone")
