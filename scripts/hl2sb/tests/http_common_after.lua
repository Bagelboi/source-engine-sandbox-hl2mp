include("testlib_load.lua")
local T = LUATEST

T.ok("local_refused", "requests to this computer and the local network are refused", function()
  local n = 0
  for url, why in pairs(LUATEST_HTTP) do
    if why ~= "the address is not a public one" then return false, url .. ": " .. tostring(why) end
    n = n + 1
  end
  return n == 6, n
end)
T.done("http_common_after")
