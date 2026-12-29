-- the client's view after firing
include("testlib_load.lua")
local T = LUATEST
local ply = _R.CBasePlayer.GetLocalPlayer()
T.ok("weapon_predicted", "client clip below full, same class name", function()
  local w = ply:GetActiveWeapon()
  print("CLIENTCLIP " .. tostring(w.m_iClip1))
  return w:GetClassname() == "weapon_hl2mpbase_scriptedweapon" and w.m_iClip1 < 6, w:GetClassname() .. " " .. w.m_iClip1
end)
T.ok("no_writes_outside", "no weapon writes or firing outside the weapon's own methods", function()
  local w = ply:GetActiveWeapon()
  local clip = w.m_iClip1
  w.m_iClip1 = 99
  return w.m_iClip1 == clip and ply.FireBullets == nil and w.SendWeaponAnim == nil and ply.SetAnimation == nil, w.m_iClip1
end)
T.ok("addon_script", "addons/<name>/lua can be loaded, the rest of an addon cannot", function()
  local inside = loadfile("addons/lua_test_addon/lua/entities/sent_lua_test_addon/cl_init.lua")
  local outside, err = loadfile("addons/lua_test_addon/outside.lua")
  return inside ~= nil and outside == nil and tostring(err):find("access denied") ~= nil, tostring(err)
end)
T.done("scripted_client")
