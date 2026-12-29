-- what the client's request did (server)
include("testlib_load.lua")
local T = LUATEST

T.ok("client_request_arrived", "the melon the client asked for exists", function()
  local r = SB.Records[#SB.Records]
  return r ~= nil and r.id == "melon" and IsValid(r.ent), r and r.id
end)
SB.Cleanup()
T.done("sandbox_after")
