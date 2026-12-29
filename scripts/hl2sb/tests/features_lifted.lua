include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("drag_lifted", "it follows the aim into the air", function()
  local at = FT.npc:GetAbsOrigin()
  local d = at - FT.start
  return d.z > 30 and d.y > 40, d.x .. " " .. d.y .. " " .. d.z
end)
FT.lifted = FT.npc:GetAbsOrigin()
T.ok("drag_switch", "another weapon lets it go as it was", function()
  ply:Weapon_Switch(ply:HasNamedPlayerItem("weapon_toolgun"))
  return FT.npc:GetMoveType() == 3, FT.npc:GetMoveType()
end)
T.done("features_lifted")
