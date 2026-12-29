-- a few seconds after tools.lua and one pull of the trigger (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("trigger_picks", "firing the tool gun picked the crate", function()
  local st = SB.State(ply)
  local weapon = ply:HasNamedPlayerItem("weapon_toolgun")
  return #st.picks == 1 and st.picks[1].ent == TT.aim and weapon.m_iClip2 == 1,
    #st.picks .. " " .. tostring(st.picks[1] and st.picks[1].ent) .. " holding " ..
    ply:GetActiveWeapon():GetClassname() .. ", tool " .. st.tool .. ", aim " ..
    tostring(SB.EyeTrace(ply) and SB.EyeTrace(ply).m_pEnt) .. ", crate " .. tostring(TT.aim) .. ", ready " ..
    ply:GetNextAttack() .. "/" .. gpGlobals.curtime() .. ", alive " .. tostring(ply:IsAlive())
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
T.ok("rope_holds", "the roped melon hangs no further than the rope", function()
  local d = TT.ropeB:GetAbsOrigin() - TT.ropeA:GetAbsOrigin()
  return d.z < -10 and d:Length() < 48, tostring(d)
end)
T.ok("elastic_holds", "the melon on the spring did not fall away", function()
  local d = TT.elB:GetAbsOrigin() - TT.elA:GetAbsOrigin()
  return d:Length() < 150, tostring(d)
end)
T.ok("ballsocket_swings", "the ball joint keeps its distance", function()
  local d = TT.ballB:GetAbsOrigin() - TT.ballA:GetAbsOrigin()
  return d.z < -4 and math.abs(d:Length() - 30) < 8, tostring(d)
end)
T.ok("frozen_stays", "the frozen melon is where it was", function()
  local z = TT.frozenByTool:GetAbsOrigin().z - TT.at(0, 0, 200).z
  return math.abs(z) < 2, z
end)
local ropeEnt = TT.ropeA
T.ok("cleanup", "cleaning up leaves no records and no constraint entities", function()
  local n = #SB.Records
  local ok = SB.Cleanup()
  return ok and n > 5 and #SB.Records == 0 and not IsValid(ropeEnt), n
end)
T.ok("cleanup_entities", "no constraint or rope entity is left", function()
  
  gEntList.CleanupDeleteList()
  local left = {}
  for _, c in ipairs({ "phys_constraint", "phys_hinge", "phys_ballsocket", "phys_lengthconstraint", "phys_spring",
                       "keyframe_rope", "logic_collision_pair" }) do
    if IsValid(gEntList.FindEntityByClassname(NULL, c)) then left[#left + 1] = c end
  end
  return #left == 0, table.concat(left, " ")
end)
SB.ClearPicks(ply)
T.done("tools_after")
