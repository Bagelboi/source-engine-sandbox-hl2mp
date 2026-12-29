-- faces posed by Lua: an NPC, a ragdoll and an animated figure (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
SB.Cleanup()
FACE = {}
local at = ply:GetAbsOrigin() + Vector(0, 0, 10)
FACE.npc = SB.SpawnObject(ply, "npc", "citizen", at + Vector(120, -60, 0), QAngle(0, 180, 0)).ent
FACE.ragdoll = SB.SpawnObject(ply, "ragdoll", SBLists.ragdoll[1].id, at + Vector(120, 60, 0), QAngle(0, 0, 0)).ent
local citizen = SB.SpawnObject(ply, "npc", "citizen", at + Vector(120, 0, 0), QAngle(0, 180, 0)).ent
FACE.figure = sbox.Animate(citizen, 180)
FACE.crate = SB.SpawnObject(ply, "prop", SBLists.prop[1].id, at + Vector(-120, 0, 0), QAngle(0, 0, 0)).ent

T.ok("has_flexes", "the NPC's face has controllers, by number and name", function()
  local e = FACE.npc
  local jaw = e:GetFlexIDByName("jaw_drop")
  local lo, hi = e:GetFlexBounds(jaw)
  return e:GetFlexNum() > 20 and e:GetFlexName(jaw) == "jaw_drop" and lo < hi, e:GetFlexNum() .. " " .. lo .. " " .. hi
end)
T.ok("set", "all three faces can be posed", function()
  for _, k in ipairs({ "npc", "ragdoll", "figure" }) do
    if not FACE[k]:SetFlexWeight("jaw_drop", 1) then return false, k end
    if not FACE[k]:SetFlexWeight(FACE[k]:GetFlexIDByName("smile"), 0.5) then return false, k end
    if not FACE[k]:SetEyeTarget(ply:EyePosition()) then return false, k end
  end
  return true
end)
T.eq("unknown_name", false, function() return FACE.npc:SetFlexWeight("no_such_flex", 1) end)
T.eq("unknown_number", false, function() return FACE.npc:SetFlexWeight(9999, 1) end)
T.eq("unknown_id", nil, function() return (FACE.npc:GetFlexIDByName("no_such_flex")) end)
T.eq("no_face", false, function() return FACE.crate:SetFlexWeight("jaw_drop", 1) end)
T.eq("no_face_count", 0, function() return FACE.crate:GetFlexNum() end)
T.raises("not_a_number", "not a number", function() FACE.npc:SetFlexWeight("jaw_drop", 0 / 0) end)
T.eq("clamped", 1, function()
  FACE.npc:SetFlexWeight("jaw_drop", 50)
  return FACE.npc:GetFlexWeight("jaw_drop")
end)
T.done("face")
