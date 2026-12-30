include("testlib_load.lua")
local T = LUATEST

T.ok("onremove_client", "ran on the client, past an error", function()
  return ORC.calls == 3, ORC.calls .. " of " .. tostring(ORC.found)
end)
T.done("onremove_client_after")
