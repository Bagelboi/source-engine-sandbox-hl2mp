include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("effect_dragged", "it was dragged along and stays where it was let go", function()
  local moved = (LUATEST_FX:GetAbsOrigin() - LUATEST_FXSTART):Length()
  local reach = (LUATEST_FX:GetAbsOrigin() - ply:Weapon_ShootPosition()):Length()
  return moved > 60 and math.abs(reach - 120) < 10, moved .. " " .. reach
end)
ply:Weapon_Switch(ply:HasNamedPlayerItem("weapon_toolgun"))
T.done("physeffect_after")
