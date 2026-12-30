-- sbnet (server): sends to the client, which has registered already
include("testlib_load.lua")
local T = LUATEST
include("netdata.lua")
local ply = UTIL.PlayerByIndex(1)
NT = { up = 0, flood = 0 }
sbnet.Receive("t_up", function(from, text) NT.up = NT.up + 1; NT.from = from; NT.text = text end)
sbnet.Receive("t_flood", function() NT.flood = NT.flood + 1 end)

T.ok("net_server_functions", "the server can send and receive", function()
  return type(sbnet.Send) == "function" and type(sbnet.Receive) == "function" and sbnet.SendToServer == nil
end)
T.raises("net_name_space", "name", function() sbnet.Send(ply, "a b", "x") end)
T.raises("net_name_long", "name", function() sbnet.Send(ply, string.rep("n", 65), "x") end)
T.raises("net_receive_type", "function", function() sbnet.Receive("t_up", 5) end)
T.raises("net_not_a_player", "player", function() sbnet.Send(gEntList.FirstEnt(), "t_down", "x") end)
T.ok("net_too_long", "more than 256 KB is refused", function()
  local ok, why = sbnet.Send(ply, "t_down", string.rep("x", 256 * 1024 + 1))
  return ok == false and why == "the text is too long", tostring(ok) .. " " .. tostring(why)
end)
T.ok("net_send_one", "a long text is taken", function() return sbnet.Send(ply, "t_down", NetData(200000)) end)
T.ok("net_send_all", "to everyone, and in order", function()
  return sbnet.Send(nil, "t_small", "a") and sbnet.Send(nil, "t_small", "b") and sbnet.Send(ply, "t_small", "")
end)
T.ok("net_send_unregistered", "a name nobody receives is not an error", function()
  return sbnet.Send(ply, "t_nobody", "x")
end)
T.done("net")
