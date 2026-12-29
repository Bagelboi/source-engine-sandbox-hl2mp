-- the VGUI bindings (client)
include("testlib_load.lua")
local T = LUATEST

T.ok("modules", "vgui, surface, scheme and input load", function()
  require("vgui")
  require("surface")
  require("scheme")
  require("input")
  return type(vgui.Panel) == "function" and type(surface.CreateFont) == "function" and
    type(scheme.GetScheme) == "function" and type(input.GetCursorPos) == "function"
end)
T.ok("panel_values", "a panel keeps its size and the script's values", function()
  LUATEST_PANEL = vgui.Panel()
  LUATEST_PANEL:SetSize(10, 20)
  LUATEST_PANEL.luatest_value = 3
  local w, t = LUATEST_PANEL:GetSize()
  return w == 10 and t == 20 and LUATEST_PANEL.luatest_value == 3, w .. " " .. t
end)
T.raises("panel_not_ours", "not made by a script", function() VGui_GetClientLuaRootPanel():SetVisible(false) end)
T.ok("panel_delete", "a panel can be marked for deletion", function()
  LUATEST_PANEL:DeletePanel()
  return true
end)
T.done("vgui_client")
