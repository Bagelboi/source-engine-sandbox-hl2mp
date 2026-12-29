-- held again, to be removed while held
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
-- nothing from an earlier step may stand in the way
SB.Cleanup()
FT.aim()
T.done("features_again")
