-- entity and player bindings on real entities (server)
include("testlib_load.lua")
local T = LUATEST

local ply = UTIL.PlayerByIndex(1)

T.ok("list_players", "at least the listen server host", function()
  local names = {}
  for i = 1, gpGlobals.maxClients() do
    local p = UTIL.PlayerByIndex(i)
    if IsValid(p) then names[#names + 1] = p:GetPlayerName() end
  end
  return #names >= 1, table.concat(names, ",")
end)
T.eq("classname", "player", function() return ply:GetClassname() end)
T.ok("player_identity", "equality, type, tostring", function()
  return ply == UTIL.PlayerByIndex(1) and ply ~= NULL and type(ply) == "entity" and ply:IsPlayer()
    and tostring(ply):find("player") ~= nil, tostring(ply)
end)
T.eq("set_health", 55, function() ply:SetHealth(55); return ply:GetHealth() end)
T.eq("health_field", 100, function() ply.m_iHealth = 100; return ply:GetHealth() end)
T.ok("set_position", "moved and moved back", function()
  local start = ply:GetAbsOrigin()
  ply:SetAbsOrigin(start + Vector(0, 0, 32))
  local moved = ply:GetAbsOrigin().z - start.z
  ply:SetAbsOrigin(start)
  return math.abs(moved - 32) < 0.1 and ply:GetAbsOrigin() == start, moved
end)
T.ok("entity_table", "values stored on an entity come back", function()
  ply.luatest_value = 7
  return UTIL.PlayerByIndex(1).luatest_value == 7 and ply:GetRefTable().luatest_value == 7, ply.luatest_value
end)
T.ok("script_method", "methods added to a metatable are found", function()
  _R.CBaseEntity.LuaTestMethod = function(self) return self:GetClassname() end
  local result = ply:LuaTestMethod()
  _R.CBaseEntity.LuaTestMethod = nil
  return result == "player", result
end)

T.ok("trace_world", "a long trace downwards hits something", function()
  local tr = trace_t()
  local from = ply:EyePosition()
  UTIL.TraceLine(from, from - Vector(0, 0, 4000), _E.MASK.SOLID, ply, 0, tr)
  return tr.fraction < 1 and tr.endpos.z < from.z, tr.fraction
end)
local model = "models/props_c17/oildrum001.mdl"
T.ok("spawn_prop", "a prop exists with its model", function()
  local prop = CreateEntityByName("prop_physics")
  prop:KeyValue("model", model)
  prop:SetModel(model)
  prop:SetAbsOrigin(ply:GetAbsOrigin() + Vector(0, 0, 24)) -- where there is room
  prop:Spawn()
  LUATEST_PROP = prop
  return IsValid(prop) and prop:GetClassname() == "prop_physics" and prop:GetModelName() == model,
    tostring(prop) .. " " .. prop:GetModelName()
end)
T.ok("find_entity", "gEntList finds it", function()
  return gEntList.FindEntityByClassname(NULL, "prop_physics") ~= NULL
end)
T.ok("trace_hits_prop", "the trace reports the prop", function()
  local tr = trace_t()
  local center = LUATEST_PROP:WorldSpaceCenter()
  UTIL.TraceLine(center + Vector(0, 0, 36), center, _E.MASK.SOLID, ply, 0, tr)
  LUATEST_TRACE = tr
  return tr:DidHit() and tr.m_pEnt == LUATEST_PROP, tostring(tr.m_pEnt)
end)
T.ok("remove_prop", "marked for removal", function()
  UTIL.Remove(LUATEST_PROP)
  return not IsValid(LUATEST_PROP)
end)

T.ok("give_weapon", "weapon_357 is given and held", function()
  local weapon = ply:GiveNamedItem("weapon_357")
  local held = ply:HasNamedPlayerItem("weapon_357")
  return IsValid(held) and held:GetClassname() == "weapon_357", tostring(held)
end)
T.ok("weapon_fields", "clip is readable and writable", function()
  local weapon = ply:HasNamedPlayerItem("weapon_357")
  weapon.m_iClip1 = 3
  return weapon.m_iClip1 == 3 and weapon:GetOwnerEntity() == ply, weapon.m_iClip1
end)
T.ok("give_ammo", "357 ammo count goes up", function()
  ply:RemoveAllAmmo()
  ply:GiveAmmo(5, "357")
  local count = ply:GetAmmoCount("357")
  return count == 5, count
end)

-- what the citizen player model will need
T.ok("set_model", "player takes a precached citizen model", function()
  local citizen = "models/humans/group03/male_01.mdl"
  local index = _R.CBaseEntity.PrecacheModel(citizen)
  ply:SetModel(citizen)
  return index > 0 and ply:GetModelName() == citizen, ply:GetModelName()
end)
-- in deathmatch the game only allows unassigned (0) and spectator (1)
T.ok("change_team", "team number changes", function()
  local before = ply:GetTeamNumber()
  ply:ChangeTeam(1)
  local after = ply:GetTeamNumber()
  ply:ChangeTeam(before)
  ply:Spawn() -- spectating took the weapons away
  return after == 1 and ply:GetTeamNumber() == before and ply:IsAlive(), before .. " -> " .. after
end)
T.ok("client_convar", "cl_playermodel of the player is readable", function()
  local value = engine.GetClientConVarValue(ply:entindex(), "cl_playermodel")
  return type(value) == "string" and #value > 0, value
end)

-- things that must be errors, not crashes
T.ok("null_entity", "NULL is invalid and compares equal to missing players", function()
  return not IsValid(NULL) and not NULL:IsValid() and UTIL.PlayerByIndex(99) == NULL and tostring(NULL) == "NULL"
end)
T.raises("null_index", "NULL entity", function() return NULL:GetClassname() end)
T.raises("null_argument", "NULL entity", function() return _R.CBaseEntity.GetClassname(NULL) end)
T.raises("wrong_type", "CBaseEntity expected", function() return _R.CBaseEntity.GetClassname(Vector()) end)
T.raises("wrong_class", "CBaseCombatWeapon expected", function() return _R.CBaseCombatWeapon.GetPrintName(ply) end)
T.raises("weapon_index_checked", "index out of range", function() return ply:GetWeapon(100000) end)
T.raises("ammo_index_checked", "index out of range", function() return ply:GetAmmoCount(-5) end)
T.raises("bone_index_checked", "index out of range", function() return ply:GetBonePosition(100000) end)
T.raises("player_not_removable", "cannot be removed", function() UTIL.Remove(ply) end)
T.raises("player_not_removable_method", "cannot be removed", function() ply:Remove() end)
T.ok("entities_in_sphere", "an oversized list is clamped", function()
  local count, list = UTIL.EntitiesInSphere(1000000, ply:GetAbsOrigin(), 512, 0)
  return count >= 1 and count <= 1024, count
end)
T.ok("recipient_filter", "all players, and a sound through it", function()
  local filter = CRecipientFilter()
  filter:AddAllPlayers()
  ply:EmitSound("Weapon_357.Single")
  local count = filter:GetRecipientCount()
  filter = nil
  collectgarbage("collect")
  return count >= 1, count
end)
T.ok("damage_info", "values are kept", function()
  local info = CTakeDamageInfo(ply, ply, 12, 0)
  return info:GetDamage() == 12 and info:GetAttacker() == ply, info:GetDamage()
end)

T.done("entities")
