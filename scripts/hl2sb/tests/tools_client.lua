-- the tool gun on the client: the HUD and the Tools tab
include("testlib_load.lua")
local T = LUATEST

T.ok("tool_hud", "the HUD names the tool and what to do", function()
  local name, help = SBToolHud()
  return name == "Weld" and help ~= nil, tostring(name) .. " / " .. tostring(help)
end)
T.ok("tools_tab", "the Tools tab lists the tools", function()
  SBMenu.tab = "tools"
  gBuildMenuInterface:ShowPanel(true)
  local used = gBuildMenuInterface.used
  gBuildMenuInterface:ShowPanel(false)
  SBMenu.tab = "prop"
  return used > #SBLists.tools + 8, used
end)
T.done("tools_client")
