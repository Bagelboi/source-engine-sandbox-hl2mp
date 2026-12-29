-- cam and sound on the client
include("testlib_load.lua")
local T = LUATEST

T.raises("cam_outside", "only works in", function() cam.Start3D2D(Vector(0, 0, 0), QAngle(0, 0, 0), 1) end)
T.ok("cam_angles", "the angle for an upright drawing that faces +X", function()
  local a = cam.TextAngle(QAngle(0, 0, 0))
  local got = string.format("%.0f %.0f %.0f", math.abs(a.x), a.y, a.z)
  return got == "0 90 90", got
end)
T.ok("sound_refuses", "PlayURL reports an address it will not load", function()
  local seen
  sound.PlayURL("file:///c:/a.wav", "", function(channel, id, name) seen = tostring(channel) .. " " .. tostring(name) end)
  return seen == "nil only http and https addresses", tostring(seen)
end)
T.done("world_client")
