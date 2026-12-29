include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("everything_gone", "nothing loose is left", function()
  local left = {}
  for _, v in ipairs(FT.loose) do
    if IsValid(v) then left[#left + 1] = v:GetClassname() end
  end
  return #left == 0 and #SB.Records == 0, table.concat(left, " ") .. " records " .. #SB.Records
end)
T.ok("everything_kept", "the player, what is carried and the map stay", function()
  local world = gEntList.FindEntityByClassname(NULL, "worldspawn")
  return ply:IsAlive() and IsValid(ply:HasNamedPlayerItem("weapon_physgun")) and IsValid(ply:HasNamedPlayerItem("weapon_toolgun"))
         and IsValid(world) and (FT.spawnpoint == NULL or IsValid(FT.spawnpoint))
end)
-- the client suite looks at the list of this one
local npc = assert(SB.SpawnObject(ply, "npc", "citizen", FT.base + Vector(150, 0, 8), QAngle(0, 180, 0))).ent
FT.anim = assert(SB.Animate(ply, npc))
local layers = {}
for i = 1, 16 do layers[i] = -1 end
sbox.ShowAnimations(ply, FT.anim, layers)
T.done("features_removed")
