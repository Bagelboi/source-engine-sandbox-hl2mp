-- what arrived, then the other way
include("testlib_load.lua")
local T = LUATEST

T.ok("net_down", "the long text arrived whole, once", function()
  return NT.count == 1 and NT.text == NetData(200000) and NT.ply == nil,
         NT.count .. " " .. #(NT.text or "") .. " " .. tostring(NT.ply)
end)
T.eq("net_down_order", "ab", function() return NT.small end)
T.raises("net_up_name", "name", function() sbnet.SendToServer("", "x") end)
T.ok("net_up_too_long", "more than 256 KB is refused", function()
  local ok, why = sbnet.SendToServer("t_up", string.rep("x", 256 * 1024 + 1))
  return ok == false and why == "the text is too long", tostring(ok) .. " " .. tostring(why)
end)
T.ok("net_up_send", "a long text is taken", function() return sbnet.SendToServer("t_up", NetData(100000)) end)
T.ok("net_up_queue", "a flood stops at the queue's size", function()
  local taken, why = 0
  for i = 1, 100 do
    local ok, reason = sbnet.SendToServer("t_flood", "x")
    if ok then taken = taken + 1 else why = reason end
  end
  return taken == 63 and why == "too much is waiting to be sent", taken .. " " .. tostring(why)
end)
T.done("net_client_after")
