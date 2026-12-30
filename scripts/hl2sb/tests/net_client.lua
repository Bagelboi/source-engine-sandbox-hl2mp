-- sbnet (client): receivers first, the server sends next
include("testlib_load.lua")
local T = LUATEST
include("netdata.lua")
NT = { count = 0 }
sbnet.Receive("t_down", function(ply, text) NT.count = NT.count + 1; NT.ply = ply; NT.text = text end)
sbnet.Receive("t_small", function(ply, text) NT.small = (NT.small or "") .. text end)

T.ok("net_client_functions", "the client can send to the server only", function()
  return type(sbnet.SendToServer) == "function" and type(sbnet.Receive) == "function" and sbnet.Send == nil
end)
T.done("net_client")
