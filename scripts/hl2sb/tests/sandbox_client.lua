-- the sandbox from the client: the one request it can make, and the menu
include("testlib_load.lua")
local T = LUATEST

T.ok("request_exists", "engine has RequestSandbox and no other command call", function()
  return type(engine.RequestSandbox) == "function" and engine.ServerCmd == nil and engine.ClientCmd == nil
end)
T.raises("request_semicolon", "only letters", function() engine.RequestSandbox("spawn", "prop", "crate;quit") end)
T.raises("request_space", "only letters", function() engine.RequestSandbox("spawn prop crate") end)
T.raises("request_newline", "only letters", function() engine.RequestSandbox("undo\nquit") end)
T.raises("request_too_long", "too long", function() engine.RequestSandbox(string.rep("a", 33)) end)
T.raises("command_not_ours", "not made by a script", function() VGui_GetClientLuaRootPanel():OnCommand("quit") end)
T.ok("find_sibling_safe", "looking for siblings beside other DLLs' panels", function()
  VGui_GetClientLuaRootPanel():FindSiblingByName("lua test nothing")
  return true
end)
engine.RequestSandbox("spawn", "prop", "melon")
-- a click on the third tab button; it is handled in a later frame
gBuildMenuInterface:ShowPanel(true)
SBMenu.tab = "prop"
gBuildMenuInterface:Update()
gBuildMenuInterface.buttons[3]:DoClick()
T.done("sandbox_client")
