-- a frame after vgui_client.lua, with +buildmenu held
include("testlib_load.lua")
local T = LUATEST

T.ok("panel_deleted", "the kept value is INVALID_PANEL and using it is an error", function()
  local used = pcall(function() LUATEST_PANEL:SetSize(1, 1) end)
  return LUATEST_PANEL == INVALID_PANEL and not used, tostring(LUATEST_PANEL)
end)
T.ok("buildmenu", "+buildmenu shows the sandbox build menu", function()
  return gBuildMenuInterface ~= nil and gBuildMenuInterface:IsVisible(), tostring(gBuildMenuInterface)
end)
T.done("vgui_client_after")
