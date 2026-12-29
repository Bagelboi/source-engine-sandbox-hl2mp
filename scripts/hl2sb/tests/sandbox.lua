-- the sandbox gamemode: spawn menu requests, undo, limits (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
ply:SnapEyeAngles(QAngle(30, ply:EyeAngles().y, 0))
SB.Cleanup()

local function request(line)
  SB.NextRequest[ply:entindex()] = nil
  return SB.Request(ply, line)
end
local function newest() return SB.Records[#SB.Records] end

T.ok("models_exist", "every model of the lists is in the game's content", function()
  local missing = {}
  for _, list in pairs(SBLists) do
    for _, v in pairs(list) do
      if type(v) == "table" and v.model and not filesystem.FileExists(v.model, "GAME") then missing[#missing + 1] = v.model end
    end
  end
  return #missing == 0, table.concat(missing, " ")
end)
T.ok("all_spawn", "every prop, ragdoll and NPC of the lists can be made", function()
  local failed = {}
  for _, cat in ipairs({ "prop", "ragdoll", "npc" }) do
    for _, v in ipairs(SBLists[cat]) do
      local r, why = SB.SpawnObject(ply, cat, v.id, ply:GetAbsOrigin() + Vector(0, 0, 400), QAngle(0, 0, 0))
      if r then SB.Remove(r) else failed[#failed + 1] = cat .. " " .. v.id .. ": " .. tostring(why) end
    end
  end
  return #failed == 0, table.concat(failed, ", ")
end)
T.ok("parts_valid", "every part of the tools and the tool gun have a model that loads, parts with physics", function()
  local failed = {}
  for _, cat in ipairs({ "thruster", "wheel", "button", "balloon", "hoverball", "dynamite", "light" }) do
    for _, v in ipairs(SBLists[cat]) do
      local r, why = SB.SpawnObject(ply, cat, v.id, ply:GetAbsOrigin() + Vector(0, 0, 400), QAngle(0, 0, 0))
      if r and r.ent:GetModelName():lower() == v.model:lower() then SB.Remove(r)
      else failed[#failed + 1] = cat .. " " .. v.id .. ": " .. tostring(why) end
    end
  end
  require("weapon")
  local gun = weapon.getweapons().weapon_toolgun
  for _, model in ipairs({ gun.viewmodel, gun.playermodel }) do
    if not filesystem.FileExists(model, "GAME") then failed[#failed + 1] = model end
  end
  return #failed == 0, table.concat(failed, ", ")
end)
T.ok("npcs_armed", "every NPC's default weapon exists and is in its hands", function()
  local unarmed = {}
  for _, v in ipairs(SBLists.npc) do
    if v.weapon then
      local r = SB.SpawnObject(ply, "npc", v.id, ply:GetAbsOrigin() + Vector(0, 0, 400), QAngle(0, 0, 0))
      local held, w = false, gEntList.FindEntityByClassname(NULL, v.weapon)
      while r and w ~= NULL do
        if w:GetOwnerEntity() == r.ent then held = true end
        w = gEntList.FindEntityByClassname(w, v.weapon)
      end
      if not held then unarmed[#unarmed + 1] = v.id .. " " .. v.weapon end
      if r then SB.Remove(r) end
    end
  end
  return #unarmed == 0, table.concat(unarmed, ", ")
end)
T.ok("spawn_prop_request", "a prop appears where the player looks", function()
  local ok, why = request("spawn prop crate")
  local r = newest()
  return ok and r and r.ent:GetClassname() == "prop_physics" and (r.ent:GetAbsOrigin() - ply:GetAbsOrigin()):Length() < 2000,
    tostring(ok) .. " " .. tostring(why)
end)
T.ok("undo", "undo removes it", function()
  local r = newest()
  local ok = request("undo")
  return ok and not IsValid(r.ent) and #SB.Records == 0, #SB.Records
end)
T.ok("spawn_npc_request", "a citizen appears alive", function()
  local ok, why = request("spawn npc citizen weapon_pistol")
  local r = newest()
  return ok and r and r.ent:GetClassname() == "npc_citizen" and r.ent:IsAlive(), tostring(why)
end)
T.ok("spawn_sent_request", "a scripted entity found by itself can be spawned", function()
  local ok, why = request("spawn sent sent_example")
  return ok and newest().ent:GetClassname() == "sent_example", tostring(why)
end)
T.ok("sent_addon_listed", "scripted entities of addons are listed", function()
  return SBFind(SBScripted("entity"), "sent_lua_test_addon") ~= nil and SBFind(SBScripted("entity"), "prop_scripted") == nil
end)
T.ok("give_request", "a weapon is given", function()
  local ok, why = request("give weapon_357")
  return ok and IsValid(ply:HasNamedPlayerItem("weapon_357")), tostring(why)
end)
T.ok("unknown_refused", "unknown ids, categories and actions are refused", function()
  local n = #SB.Records
  local a = request("spawn prop nothing")
  local b = request("spawn thruster thruster")
  local c = request("spawn npc npc_citizen")
  local d = request("give item_healthkit")
  local e = request("explode")
  local f = request("spawn sent prop_scripted")
  return not (a or b or c or d or e or f) and #SB.Records == n
end)
T.ok("bad_characters", "a request with other characters is refused", function()
  local n = #SB.Records
  return not request("spawn prop crate;quit") and not request('spawn prop "crate"') and #SB.Records == n
end)
T.ok("rate_limit", "the second request at once is refused", function()
  request("spawn prop crate")
  local ok, why = SB.Request(ply, "spawn prop crate")
  return not ok and why == "too fast", tostring(why)
end)
T.ok("limit", "a limit stops the next spawn", function()
  local var = cvar.FindVar("sbox_maxprops")
  var:SetValue("0")
  local ok, why = request("spawn prop crate")
  var:SetValue("200")
  return not ok and tostring(why):find("limit") ~= nil, tostring(why)
end)
T.ok("removeall", "remove all mine leaves nothing", function()
  local ent = newest().ent
  local ok = request("removeall")
  return ok and #SB.Records == 0 and not IsValid(ent), #SB.Records
end)
SB.NextRequest[ply:entindex()] = nil
T.done("sandbox")
