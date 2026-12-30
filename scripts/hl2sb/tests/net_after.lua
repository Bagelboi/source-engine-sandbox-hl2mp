include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("net_up", "the long text arrived whole, once, from the player who sent it", function()
  return NT.up == 1 and NT.text == NetData(100000) and NT.from == ply,
         NT.up .. " " .. #(NT.text or "") .. " " .. tostring(NT.from)
end)
T.eq("net_up_flood", 63, function() return NT.flood end)
T.done("net_after")
