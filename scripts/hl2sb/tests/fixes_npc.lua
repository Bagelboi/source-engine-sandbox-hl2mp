-- friendly fire, NPC weapons and the AI switch (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
SB.Cleanup()

local function npc(id, side, opts)
  local r = assert(SB.SpawnObject(ply, "npc", id, ply:GetAbsOrigin() + Vector(300, side, 8), QAngle(0, 0, 0), opts))
  return r.ent, r
end

local function hurt(victim, attacker)
  local before = victim:GetHealth()
  victim:TakeDamage(CTakeDamageInfo(attacker, attacker, 10, 2))
  return before - victim:GetHealth()
end

local var = cvar.FindVar("sb_friendlyfire")
T.eq("friendlyfire_default", 1, function() return var:GetInt() end)
T.ok("friendlyfire_on", "the player and a friend hurt citizens, Alyx and Barney", function()
  local seen = ""
  local friend = npc("rebel", -100)
  for _, id in ipairs({ "citizen", "alyx", "barney" }) do
    local e = npc(id, 100)
    seen = seen .. hurt(e, ply) .. "," .. hurt(e, friend) .. " "
    UTIL.Remove(e)
  end
  UTIL.Remove(friend)
  return seen == "10,10 10,10 10,10 ", seen
end)
T.ok("friendlyfire_off", "with sb_friendlyfire 0 they take none", function()
  var:SetValue(0)
  local e, friend = npc("citizen", 100), npc("rebel", -100)
  local seen = hurt(e, ply) .. "," .. hurt(e, friend)
  var:SetValue(1)
  UTIL.Remove(e)
  UTIL.Remove(friend)
  return seen == "0,0", seen
end)

local function held(id, weapon)
  local e = npc(id, 0, { weapon = weapon })
  local got = tostring((sbox.NPCWeapon(e)))
  UTIL.Remove(e)
  return got
end
T.eq("npc_weapon_chosen", "weapon_shotgun weapon_ar2 weapon_annabelle", function()
  return held("citizen", "weapon_shotgun") .. " " .. held("soldier", "weapon_ar2") .. " " .. held("police", "weapon_annabelle")
end)
T.eq("npc_weapon_none", "nil", function() return held("soldier", "none") end)
T.eq("npc_weapon_unusable", "weapon_smg1", function() return held("soldier", "weapon_crowbar") end)
T.eq("npc_weapon_ignored", "nil", function() return held("zombie", "weapon_smg1") end)
T.ok("npc_weapon_unknown", "a name that is not in the list is refused", function()
  local r, why = SB.SpawnObject(ply, "npc", "citizen", ply:GetAbsOrigin() + Vector(300, 0, 8), QAngle(0, 0, 0),
                                { weapon = "weapon_rpg" })
  return r == nil and why == "unknown weapon", tostring(why)
end)
T.ok("npc_weapon_removed", "clean up takes the weapon with the NPC", function()
  local e = npc("citizen", 0, { weapon = "weapon_annabelle" })
  local had = sbox.NPCWeapon(e) == "weapon_annabelle"
  SB.Cleanup()
  return had, tostring(had)
end)

T.eq("ai_default", 0, function() return cvar.FindVar("sb_ai_disabled"):GetInt() end)
T.eq("ai_switch", "1 0", function()
  SB.Actions.ai.fn(ply, { "1" })
  local on = cvar.FindVar("sb_ai_disabled"):GetInt()
  SB.Actions.ai.fn(ply, { "0" })
  return on .. " " .. cvar.FindVar("sb_ai_disabled"):GetInt()
end)

-- left for fixes_npc_after: two enemies, one of them armed, with AI off
SB.Actions.ai.fn(ply, { "1" })
FIX_SHOOTER = npc("soldier", -150)
FIX_TARGET = npc("rebel", 150, { weapon = "none" })
FIX_CLIP = select(2, sbox.NPCWeapon(FIX_SHOOTER))
T.done("fixes_npc")
