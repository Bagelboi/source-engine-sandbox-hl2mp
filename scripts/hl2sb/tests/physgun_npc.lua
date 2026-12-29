-- the physgun and a spawned NPC (server)
include("testlib_load.lua")
local T = LUATEST

local ply = UTIL.PlayerByIndex(1)

T.ok("physgun_given", "the sandbox loadout has the physgun", function()
  ply:Spawn()
  local gun = ply:HasNamedPlayerItem("weapon_physgun")
  return IsValid(gun) and gun:GetClassname() == "weapon_physgun", tostring(gun)
end)
T.ok("npc_spawns", "npc_citizen exists with a model and stays alive", function()
  local npc = CreateEntityByName("npc_citizen")
  npc:SetAbsOrigin(ply:GetAbsOrigin() + Vector(64, 0, 8))
  npc:Spawn()
  local ok = IsValid(npc) and npc:GetClassname() == "npc_citizen" and npc:IsAlive() and #npc:GetModelName() > 0
  local seen = tostring(npc)
  if IsValid(npc) then UTIL.Remove(npc) end
  return ok, seen
end)
T.done("physgun_npc")
