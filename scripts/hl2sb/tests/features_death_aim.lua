include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
-- nothing from an earlier step may stand in the way
SB.Cleanup()
FT.aim()
T.done("features_death_aim")
