include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
T.ok("drag_death", "the holder dies: the citizen is let go", function()
  return not ply:IsAlive() and FT.npc:IsAlive() and FT.npc:GetMoveType() == 3,
         tostring(ply:IsAlive()) .. " " .. FT.npc:GetMoveType()
end)
ply:Spawn()
SB.Cleanup()
sbox.RemoveClutter()
T.done("features_death")
