-- aims the physgun at a citizen; the runner then holds +attack
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

function FT.aim()
  local npc = assert(SB.SpawnObject(ply, "npc", "citizen", FT.base + Vector(160, 0, 8), QAngle(0, 180, 0))).ent
  FT.npc, FT.health, FT.start = npc, npc:GetHealth(), npc:GetAbsOrigin()
  if not IsValid(ply:HasNamedPlayerItem("weapon_physgun")) then ply:GiveNamedItem("weapon_physgun") end
  ply:Weapon_Switch(ply:HasNamedPlayerItem("weapon_physgun"))
  local d = npc:WorldSpaceCenter() - ply:Weapon_ShootPosition()
  ply:SnapEyeAngles(QAngle(-math.deg(math.atan2(d.z, math.sqrt(d.x * d.x + d.y * d.y))), math.deg(math.atan2(d.y, d.x)), 0))
end
T.ok("drag_setup", "a citizen in front of the physgun", function()
  FT.aim()
  return true
end)
T.done("features_aim")
