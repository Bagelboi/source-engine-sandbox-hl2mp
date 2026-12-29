include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
T.ok("weapon_picked_up", "held again after touching it", function()
  return ply:HasNamedPlayerItem("weapon_hl2mpbase_scriptedweapon") == LUATEST_WEAPON,
    tostring(ply:HasNamedPlayerItem("weapon_hl2mpbase_scriptedweapon")) ..
    (LUATEST_WEAPON:IsValid() and (" player " .. tostring(ply:GetAbsOrigin()) .. " weapon " ..
     tostring(LUATEST_WEAPON:GetAbsOrigin()) .. " alive " .. tostring(ply:IsAlive())) or " weapon gone")
end)
T.done("scripted_after")
