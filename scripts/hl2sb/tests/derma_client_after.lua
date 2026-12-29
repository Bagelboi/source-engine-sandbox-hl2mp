-- a frame after derma_client.lua
include("testlib_load.lua")
local T = LUATEST

T.ok("removed", "a removed panel is INVALID_PANEL", function()
  return LUATEST_DERMA.gone == INVALID_PANEL and not IsValid(LUATEST_DERMA.gone), tostring(LUATEST_DERMA.gone)
end)
T.ok("editor", "the console command opened the example editor", function()
  local found = false
  local root = VGui_GetClientLuaRootPanel()
  for i = 0, root:GetChildCount() - 1 do
    local child = root:GetChild(i)
    local ok, is = pcall(function() return child.text ~= nil and child.status ~= nil end)
    if ok and is then
      found = child:IsVisible() and child.text:IsMultiline()
      child:Close()
    end
  end
  return found, tostring(found)
end)
T.done("derma_client_after")
