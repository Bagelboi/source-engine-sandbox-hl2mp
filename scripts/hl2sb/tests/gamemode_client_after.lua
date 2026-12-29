include("testlib_load.lua")
local T = LUATEST
T.ok("hud_hook", "HudElementShouldDraw was called with element names", function()
  hook.remove("HudElementShouldDraw", "luatest")
  return LUATEST_HUD.CHudHealth == true, tostring(LUATEST_HUD.CHudHealth)
end)
T.done("gamemode_client_after")
