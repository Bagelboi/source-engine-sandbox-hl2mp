-- footsteps and the animation tool (server); the physgun part follows in
-- features_aim.lua and after
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
SB.Cleanup()
FT = { base = ply:GetAbsOrigin() }
local function at(x, y, z) return FT.base + Vector(x, y, z) end
local function packed(file) return filesystem.FileExists("sound/sb_footsteps/" .. file, "GAME") end

T.ok("steps_by_surface", "wood, metal and grass sound different", function()
  local seen = {}
  for _, s in ipairs({ "wood", "metal", "grass", "concrete" }) do seen[#seen + 1] = sbox.StepSound(ply, s) end
  local ok = true
  for i, want in ipairs({ "wood", "metal", "grass", "concrete" }) do
    local got = seen[i]:lower()
    if packed(want .. "1.wav") then ok = ok and got:find("^sb_footsteps/" .. want .. "%d%.wav$") ~= nil
    else ok = ok and got ~= "" and not got:find("sb_footsteps") end
  end
  return ok, table.concat(seen, " ")
end)
T.ok("steps_hl2_rest", "a surface the pack has nothing for keeps HL2's step", function()
  local got = sbox.StepSound(ply, "glass")
  return got ~= "" and not got:find("sb_footsteps"), got
end)

local function sequence(ent, pick)
  for i = 0, sbox.SequenceCount(ent) - 1 do
    local name = ent:GetSequenceName(i):lower()
    if pick(name) then return i, name end
  end
end

T.ok("animate_npc", "an NPC becomes an upright animated thing in its default pose", function()
  local npc = assert(SB.SpawnObject(ply, "npc", "citizen", at(-150, -100, 8), QAngle(0, 30, 0))).ent
  local model = npc:GetModelName()
  local ent, why = SB.Animate(ply, npc)
  if not ent then return false, why end
  FT.anim = ent
  local a = ent:GetAbsAngles()
  local r = SB.RecordOf(ent)
  return ent:GetClassname() == "sb_animated" and ent:GetModelName() == model and a.x == 0 and a.z == 0
         and r and r.cat == "anim" and sbox.GetLayer(ent, 0) == -1 and sbox.GetLayer(ent, 1) == -1,
         ent:GetClassname() .. " " .. a.y .. " seq " .. ent:GetSequence()
end)
T.ok("animate_layers", "a base animation and a gesture on another layer", function()
  local ent = FT.anim
  local base = assert(sequence(ent, function(n) return n:find("walk") end))
  local gesture = assert(sequence(ent, function(n) return n:find("gesture") end))
  local i = ent:entindex()
  local a = SB.Request(ply, "anim " .. i .. " 0 " .. base)
  local b = SB.Request(ply, "anim " .. i .. " 3 " .. gesture)
  FT.base_seq, FT.gesture = base, gesture
  return a and b and sbox.GetLayer(ent, 0) == base and sbox.GetLayer(ent, 3) == gesture
         and sbox.GetLayer(ent, 2) == -1, base .. " " .. gesture
end)
T.ok("animate_checked", "numbers out of range and others' things are refused", function()
  local i = FT.anim:entindex()
  local bad = {
    "anim " .. i .. " 16 1", "anim " .. i .. " -1 1", "anim " .. i .. " 0 100000", "anim " .. i .. " 0 -2",
    "anim " .. i .. " 0 1.5", "anim 1 0 1", "anim 0 0 1", "animstop 99999",
  }
  for _, request in ipairs(bad) do
    if SB.Request(ply, request) then return false, request end
  end
  return sbox.GetLayer(FT.anim, 0) == FT.base_seq
end)
T.ok("animate_ragdoll", "a ragdoll is stood up, and undo removes it", function()
  local doll = assert(SB.SpawnObject(ply, "ragdoll", "male", at(-150, 100, 40), QAngle(0, 0, 0))).ent
  local ent, why = SB.Animate(ply, doll)
  if not ent then return false, why end
  local class = ent:GetClassname()
  local ok = SB.Undo(ply)
  local left = 0
  for _, r in ipairs(SB.Records) do
    if r.cat == "anim" then left = left + 1 end
  end
  return class == "sb_animated" and ok and left == 1, class .. " " .. left
end)
T.ok("animate_refused", "a prop with one pose cannot be animated", function()
  local crate = assert(SB.SpawnObject(ply, "prop", "crate", at(-150, 200, 40), QAngle(0, 0, 0))).ent
  local ent, why = SB.Animate(ply, crate)
  SB.Undo(ply)
  return ent == nil, tostring(why)
end)
T.ok("animate_not_saved", "a save leaves the animated thing out and still works", function()
  local crate = assert(SB.SpawnObject(ply, "prop", "crate", at(-150, 200, 40), QAngle(0, 0, 0))).ent
  local snap = SB.Snapshot(function() return true end)
  SB.Undo(ply)
  local ok, message = SB.Save(ply, "slot_test")
  return #snap.objs == 1 and snap.objs[1].cat == "prop" and IsValid(FT.anim), #snap.objs .. " " .. tostring(message)
end)
T.ok("animate_humans", "every listed ragdoll with animations can be animated", function()
  local failed, n = {}, 0
  for _, v in ipairs(SBLists.ragdoll) do
    local r = SB.SpawnObject(ply, "ragdoll", v.id, at(-150, 100, 40), QAngle(0, 0, 0))
    if not r then
      failed[#failed + 1] = v.id
    elseif sbox.SequenceCount(r.ent) > 1 then
      if SB.Animate(ply, r.ent) then n = n + 1 else failed[#failed + 1] = v.id end
    end
    SB.Undo(ply)
  end
  return #failed == 0 and n > 60, n .. " animated, failed: " .. table.concat(failed, " ")
end)
T.done("features")
