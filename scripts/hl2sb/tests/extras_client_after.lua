include("testlib_load.lua")
local T = LUATEST

if not EXC.present then
  T.skip("client_level")
  T.done("extras_client_after")
  return
end
T.ok("client_level", "a playing channel has a loudness, a stopped one none", function()
  local state = EXC.channel:GetState()
  local playing = EXC.channel:GetLevel()
  EXC.channel:Pause()
  local paused = EXC.channel:GetLevel()
  EXC.channel:Stop()
  return state == 1 and playing > 0.4 and playing < 0.6 and paused == 0,
         "state " .. state .. " playing " .. playing .. " paused " .. paused
end)
T.done("extras_client_after")
