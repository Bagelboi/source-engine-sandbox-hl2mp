-- a moment later, walk onto it
include("testlib_load.lua")
UTIL.PlayerByIndex(1):SetAbsOrigin(LUATEST_WEAPON:GetAbsOrigin())
LUATEST.done("scripted_pickup")
