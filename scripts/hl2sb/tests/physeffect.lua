-- the physgun and an effect: aimed at its origin; the runner then holds +attack
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
SB.Cleanup()
ply:SnapEyeAngles(QAngle(-10, ply:EyeAngles().y, 0))

T.ok("effect_aimed", "an effect in front of the physgun", function()
  if not IsValid(ply:HasNamedPlayerItem("weapon_physgun")) then ply:GiveNamedItem("weapon_physgun") end
  ply:Weapon_Switch(ply:HasNamedPlayerItem("weapon_physgun"))
  local forward = Vector()
  mathlib.AngleVectors(ply:EyeAngles(), forward)
  local r = assert(SB.SpawnObject(ply, "model", SBModelId("models/perftest/rocksground01c.mdl"),
                                  ply:GetAbsOrigin() + Vector(0, 0, 400), QAngle(0, 0, 0)))
  LUATEST_FX = r.ent
  r.ent:SetAbsOrigin(ply:Weapon_ShootPosition() + forward * 120)
  LUATEST_FXSTART = r.ent:GetAbsOrigin()
  return sbox.FindEffect(ply) == r.ent
end)
T.done("physeffect")
