-- run a moment after entities.lua: the removed prop is really gone now
include("testlib_load.lua")
local T = LUATEST
T.ok("removed_is_invalid", "IsValid false and equal to NULL", function()
  return not IsValid(LUATEST_PROP) and LUATEST_PROP == NULL, tostring(LUATEST_PROP)
end)
T.raises("removed_method", "NULL entity", function() return LUATEST_PROP:GetClassname() end)
T.raises("removed_write", "NULL entity", function() LUATEST_PROP.x = 1 end)
T.ok("removed_trace", "a kept trace no longer points at it", function()
  return LUATEST_TRACE.m_pEnt == NULL, tostring(LUATEST_TRACE.m_pEnt)
end)
T.done("entities_after")
