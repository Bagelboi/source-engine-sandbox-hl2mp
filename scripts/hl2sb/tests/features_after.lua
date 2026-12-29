include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("drag_dropped", "let go it falls, unhurt, and walks again", function()
  local npc = FT.npc
  local at = npc:GetAbsOrigin()
  return npc:IsAlive() and npc:GetHealth() == FT.health and npc:GetMoveType() == 3
         and at.z < FT.lifted.z - 20 and math.abs(at.z - FT.start.z) < 24,
         "z " .. at.z .. " from " .. FT.lifted.z .. ", floor " .. FT.start.z .. ", health " .. npc:GetHealth()
end)
T.ok("animate_playing", "the animations have run on", function()
  local ent = FT.anim
  local a, b = sbox.GetLayerCycle(ent, 0), sbox.GetLayerCycle(ent, 3)
  return (a > 0 or b > 0) and sbox.GetLayer(ent, 3) == FT.gesture, a .. " " .. b
end)
T.ok("animate_stop_all", "stop all gives the default pose back", function()
  SB.Request(ply, "animstop " .. FT.anim:entindex())
  return sbox.GetLayer(FT.anim, 0) == -1 and sbox.GetLayer(FT.anim, 3) == -1
end)

-- things no record lists, to be removed with the rest
local function loose(class, offset, model)
  local e = CreateEntityByName(class)
  if model then e:KeyValue("model", model) end
  e:SetAbsOrigin(FT.base + offset)
  e:Spawn()
  return e
end
T.ok("everything_setup", "loose things and a dropped weapon", function()
  FT.loose = {
    loose("npc_zombie", Vector(-200, -200, 8)),
    loose("prop_physics", Vector(-200, 0, 40), "models/props_junk/wood_crate001a.mdl"),
    loose("prop_ragdoll", Vector(-200, 200, 40), "models/humans/group01/male_07.mdl"),
    loose("item_battery", Vector(-100, 200, 40)),
    FT.npc, FT.anim,
  }
  local gun = loose("weapon_smg1", Vector(-100, -200, 40))
  gun:AddSpawnFlags(2 ^ 30)   -- SF_NORESPAWN, what a dropped weapon has
  FT.loose[#FT.loose + 1] = gun
  local map = 0
  local e = gEntList.FindEntityByClassname(NULL, "info_player_deathmatch")
  FT.spawnpoint = e
  local made = 0
  for _, v in ipairs(FT.loose) do
    if IsValid(v) and not sbox.IsMapEntity(v) then made = made + 1 end
  end
  return made == #FT.loose, made .. " of " .. #FT.loose
end)
T.ok("everything_host", "the host's request removes it all", function()
  return (SB.Request(ply, "removeeverything"))
end)
T.done("features_after")
