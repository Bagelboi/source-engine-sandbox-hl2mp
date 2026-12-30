-- the physgun on a ragdoll's head: aimed from above; the runner then holds
-- +attack (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("ragdoll_spawns", "a ragdoll to take by the head", function()
  ply:Spawn()
  SB.Cleanup()
  if not IsValid(ply:HasNamedPlayerItem("weapon_physgun")) then ply:GiveNamedItem("weapon_physgun") end
  ply:Weapon_Switch(ply:HasNamedPlayerItem("weapon_physgun"))
  local r = assert(SB.SpawnObject(ply, "model", SBModelId("models/humans/group01/male_07.mdl"),
                                  ply:GetAbsOrigin() + Vector(150, 0, 20), QAngle(0, 150, 0)))
  FIX_RAGDOLL = r.ent
  return IsValid(FIX_RAGDOLL), tostring(FIX_RAGDOLL)
end)
T.done("fixes_ragdoll")
