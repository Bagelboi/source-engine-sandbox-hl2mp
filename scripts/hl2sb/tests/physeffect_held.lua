include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("effect_taken", "the physgun holds it where it was", function()
  return IsValid(LUATEST_FX) and (LUATEST_FX:GetAbsOrigin() - LUATEST_FXSTART):Length() < 8,
    (LUATEST_FX:GetAbsOrigin() - LUATEST_FXSTART):Length()
end)
-- look aside: it has to come along
local a = ply:EyeAngles()
ply:SnapEyeAngles(QAngle(-25, a.y + 40, 0))
T.done("physeffect_held")
