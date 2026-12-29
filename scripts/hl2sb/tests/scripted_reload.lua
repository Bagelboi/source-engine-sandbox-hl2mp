-- after +reload: then drop the weapon
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
T.ok("weapon_reloaded", "the clip is full again", function()
  local w = ply:GetActiveWeapon()
  return w.m_iClip1 == 6, w.m_iClip1
end)
T.ok("weapon_dropped", "dropped on the ground", function()
  local w = ply:GetActiveWeapon()
  LUATEST_WEAPON = w
  ply:Weapon_Drop(w)
  return ply:HasNamedPlayerItem("weapon_hl2mpbase_scriptedweapon") == NULL and w:IsValid()
end)
T.done("scripted_reload")
