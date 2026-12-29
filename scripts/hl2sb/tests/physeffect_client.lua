-- a halo at the effect's origin while the physgun is out (client)
include("testlib_load.lua")
local T = LUATEST

T.ok("halo_shown", "one halo, on the screen", function()
  local halos = SBHalos()
  local h = halos[1]
  return #halos == 1 and h.x > 0 and h.x < UTIL.ScreenWidth() and h.y > 0 and h.y < UTIL.ScreenHeight(),
    #halos .. " " .. tostring(h and (h.x .. "," .. h.y))
end)
T.done("physeffect_client")
