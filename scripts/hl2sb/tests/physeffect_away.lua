-- no halo without the physgun (client)
include("testlib_load.lua")
local T = LUATEST

T.eq("halo_hidden", 0, function() return #SBHalos() end)
T.done("physeffect_away")
