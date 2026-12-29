-- gamemode and a client hook. HUD elements ask every frame, see gamemode_client_after.lua
include("testlib_load.lua")
local T = LUATEST

T.eq("name", "Sandbox", function() return _GAMEMODE.Name end)
T.eq("hook_changes_view", 42, function()
  local ply = ToHL2MPPlayer(_R.CBasePlayer.GetLocalPlayer())
  hook.add("CalcPlayerView", "luatest", function(p, origin, angles) return origin, angles, 42 end)
  local _, _, _, _, fov = ply:CalcView()
  hook.remove("CalcPlayerView", "luatest")
  return fov
end)
LUATEST_HUD = {}
hook.add("HudElementShouldDraw", "luatest", function(name) LUATEST_HUD[name] = true end)
T.done("gamemode_client")
