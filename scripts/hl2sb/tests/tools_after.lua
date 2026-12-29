-- a few seconds after tools.lua and one pull of the trigger (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("trigger_picks", "firing the tool gun picked the crate", function()
  local st = SB.State(ply)
  local weapon = ply:HasNamedPlayerItem("weapon_toolgun")
  return #st.picks == 1 and st.picks[1].ent == TT.aim and weapon.m_iClip2 == 1,
    #st.picks .. " " .. tostring(st.picks[1] and st.picks[1].ent)
end)
T.ok("weld_holds", "the welded melon did not fall", function()
  local z = TT.weldB:GetAbsOrigin().z - TT.weldA:GetAbsOrigin().z
  return math.abs(z) < 8, z
end)
T.ok("axis_turns", "the hinged melon swung down at the same distance", function()
  local d = TT.axisB:GetAbsOrigin() - TT.axisA:GetAbsOrigin()
  return d.z < -10 and math.abs(d:Length() - 40) < 8, tostring(d)
end)
T.ok("nocollide_passes", "the melon fell through the crate", function()
  return TT.ncB:GetAbsOrigin().z < TT.at(0, 0, 70).z, TT.ncB:GetAbsOrigin().z - TT.at(0, 0, 0).z
end)
T.ok("removed_prop_no_error", "removing a welded prop leaves no record behind", function()
  local n = #SB.Records
  UTIL.Remove(TT.weldB)
  SB.Sweep()
  return #SB.Records == n - 2, #SB.Records - n
end)
SB.Cleanup()
SB.ClearPicks(ply)
T.done("tools_after")
