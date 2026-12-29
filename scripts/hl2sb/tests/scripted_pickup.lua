-- a moment later, touch it. The weapon is brought to the player: where a drop
-- lands may be out of the player's sight, and the engine refuses that pickup
include("testlib_load.lua")
local ply = UTIL.PlayerByIndex(1)
LUATEST_WEAPON:Teleport(ply:GetAbsOrigin() + Vector(0, 0, 8), QAngle(0, 0, 0), Vector(0, 0, 0))
LUATEST.done("scripted_pickup")
