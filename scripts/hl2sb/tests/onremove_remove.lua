include("testlib_load.lua")
local T = LUATEST

T.ok("onremove_remove", "removed", function()
  UTIL.Remove(OR.plain)
  UTIL.Remove(OR.broken)
  UTIL.Remove(OR.again)
  return true
end)
T.done("onremove_remove")
