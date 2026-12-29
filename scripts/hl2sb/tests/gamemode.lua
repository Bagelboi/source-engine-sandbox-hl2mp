-- gamemode loading and the main hooks (server)
include("testlib_load.lua")
local T = LUATEST

local ply = UTIL.PlayerByIndex(1)

local function damage(amount)
  ply:TakeDamage(CTakeDamageInfo(ply, ply, amount, 0))
end

T.eq("name", "Sandbox", function() return _GAMEMODE.Name end)
T.ok("spawn_hooks", "PlayerSpawn and GiveDefaultItems get the player", function()
  local seen = {}
  hook.add("PlayerSpawn", "luatest", function(p) seen[#seen + 1] = p == ply and "spawn" or tostring(p) end)
  hook.add("GiveDefaultItems", "luatest", function(p) seen[#seen + 1] = p == ply and "items" or tostring(p) end)
  ply:Spawn()
  hook.remove("PlayerSpawn", "luatest")
  hook.remove("GiveDefaultItems", "luatest")
  local result = table.concat(seen, ",")
  return result == "spawn,items", result
end)
T.ok("loadout", "the sandbox and deathmatch items", function()
  return IsValid(ply:HasNamedPlayerItem("weapon_physcannon")) and IsValid(ply:HasNamedPlayerItem("weapon_pistol"))
end)
T.ok("damage_hook", "returning false from AllowDamage blocks the damage", function()
  ply.m_iHealth = 100
  local amount
  hook.add("AllowDamage", "luatest", function(victim, info)
    if victim == ply then amount = info:GetDamage() end
    return false
  end)
  damage(10)
  local blocked = ply:GetHealth()
  hook.remove("AllowDamage", "luatest")
  damage(10)
  local taken = ply:GetHealth()
  ply.m_iHealth = 100
  return amount == 10 and blocked == 100 and taken < 100, tostring(amount) .. " " .. blocked .. " " .. taken
end)
T.ok("erroring_hook", "an erroring hook is dropped, the spawn goes on", function()
  hook.add("PlayerSpawn", "luatest_boom", function() error("boom_hook") end)
  ply:RemoveAllAmmo()
  ply:Spawn()
  local left = hook.gethooks("PlayerSpawn").luatest_boom
  return left == nil and ply:IsAlive() and ply:GetAmmoCount("Pistol") > 0, tostring(left)
end)
T.ok("death_hook", "PlayerKilled gets victim and damage", function()
  local seen
  hook.add("PlayerKilled", "luatest", function(victim, info) seen = victim == ply and info:GetAttacker() == ply end)
  damage(1000)
  local dead = not ply:IsAlive()
  hook.remove("PlayerKilled", "luatest")
  ply:Spawn()
  return dead and seen == true and ply:IsAlive(), tostring(dead) .. " " .. tostring(seen)
end)
T.done("gamemode")
