-- what the click in the menu did
include("testlib_load.lua")
local T = LUATEST

T.eq("menu_click", "npc", function() return SBMenu.tab end)
SBMenu.tab = "prop"
gBuildMenuInterface:ShowPanel(false)
T.done("sandbox_client_after")
