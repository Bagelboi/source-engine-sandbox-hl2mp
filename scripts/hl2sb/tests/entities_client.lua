include("testlib_load.lua")
local T = LUATEST

local ply = _R.CBasePlayer.GetLocalPlayer()

T.ok("local_player", "the local player", function()
  return IsValid(ply) and ply:GetClassname() == "player" and ply == UTIL.PlayerByIndex(engine.GetLocalPlayer()),
    tostring(ply)
end)
T.ok("player_reads", "health, position, weapon", function()
  return ply:GetHealth() > 0 and ply:GetAbsOrigin() ~= nil and IsValid(ply:GetActiveWeapon()),
    ply:GetHealth() .. " " .. tostring(ply:GetActiveWeapon())
end)
T.ok("no_entity_writes", "no setters, removal or creation", function()
  return ply.SetHealth == nil and ply.Remove == nil and ply.SetModel == nil and ply.SetAbsOrigin == nil
    and ply.KeyValue == nil and ply.Spawn == nil and CreateEntityByName == nil and UTIL.Remove == nil
    and UTIL.SetOrigin == nil and ply.GiveNamedItem == nil and gEntList == nil
end)
T.ok("field_write_is_local", "writing m_iHealth changes nothing in the engine", function()
  local health = ply:GetHealth()
  ply.m_iHealth = 999
  return ply:GetHealth() == health and ply.m_iHealth == health, ply.m_iHealth
end)
T.raises("weapon_index_checked", "index out of range", function() return ply:GetWeapon(100000) end)
T.raises("ammo_index_checked", "index out of range", function() return ply:GetAmmoCount(100000) end)
T.ok("null_entity", "NULL is invalid", function() return not IsValid(NULL) and UTIL.PlayerByIndex(99) == NULL end)
T.ok("trace", "a client trace hits something", function()
  local tr = trace_t()
  local from = ply:EyePosition()
  UTIL.TraceLine(from, from - Vector(0, 0, 4000), _E.MASK.SOLID, ply, 0, tr)
  return tr.fraction < 1, tr.fraction
end)
T.raises("trace_readonly", "attempt to index", function() trace_t().m_pEnt = ply end)
T.done("entities_client")
