-- after +attack
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
T.ok("weapon_fired", "firing takes ammunition from the clip", function()
  local w = ply:GetActiveWeapon()
  LUATEST_CLIP = w.m_iClip1
  return w:GetClassname() == "weapon_hl2mpbase_scriptedweapon" and w.m_iClip1 < 6, w.m_iClip1
end)
T.ok("trigger_fired", "StartTouch ran for the player", function() return LUATEST_TRIGGERED == true end)
T.ok("removed_itself", "the handle is invalid after Remove", function() return LUATEST_REMOVED == true end)
print("CLIP " .. tostring(LUATEST_CLIP))
T.done("scripted_fired")
