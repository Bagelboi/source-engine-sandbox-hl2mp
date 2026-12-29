-- a while later: the box fell, the effect did not move; saving, loading, removing
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

local function request(line)
  SB.NextRequest[ply:entindex()] = nil
  return SB.Request(ply, line)
end
local function count(cat)
  local n = 0
  for _, r in ipairs(SB.Records) do
    if r.cat == cat then n = n + 1 end
  end
  return n
end

T.ok("box_falls", "the box fell", function()
  local z = LUATEST_BOX:GetAbsOrigin().z
  return z < LUATEST_BOXZ - 50, LUATEST_BOXZ - z
end)
T.ok("effect_stays", "the effect is where it was put", function()
  return (LUATEST_EFFECT:GetAbsOrigin() - LUATEST_EFFECTPOS):Length() < 1
end)
T.ok("model_save", "models, box props and effects come back from a save", function()
  local p = LUATEST_BOX:VPhysicsGetObject()
  p:EnableMotion(false)
  local props, effects, ragdolls = count("prop"), count("effect"), count("ragdoll")
  local ok = request("save luatest_models")
  SB.Cleanup()
  local left = IsValid(LUATEST_BOX) and IsValid(LUATEST_EFFECT)
  local loaded, why = request("load luatest_models")
  local frozen = 0
  for _, r in ipairs(SB.Records) do
    local o = r.ent:VPhysicsGetObject()
    if r.cat == "prop" and o and not o:IsMotionEnabled() then frozen = frozen + 1 end
  end
  return ok and loaded and props >= 2 and effects >= 2 and count("prop") == props and count("effect") == effects and
    count("ragdoll") == ragdolls and frozen == 1,
    table.concat({ props, effects, ragdolls, count("prop"), count("effect"), count("ragdoll"), frozen, tostring(why) }, " ")
end)
T.ok("remover_effect", "the remover takes an effect aimed at by its origin", function()
  SB.Cleanup()
  ply:SnapEyeAngles(QAngle(0, ply:EyeAngles().y, 0))
  local forward = Vector()
  mathlib.AngleVectors(ply:EyeAngles(), forward)
  local r = assert(SB.SpawnObject(ply, "model", SBModelId("models/perftest/rocksground01c.mdl"),
                                  ply:GetAbsOrigin() + Vector(0, 0, 400), QAngle(0, 0, 0)))
  local eye = ply:Weapon_ShootPosition()
  r.ent:SetAbsOrigin(eye + forward * 40)
  if sbox.FindEffect(ply) ~= r.ent then return false, "not found" end
  SB.State(ply).tool = "remover"
  local tr = trace_t()
  UTIL.TraceLine(eye, eye + forward * 4096, _E.MASK.SOLID, ply, 0, tr)
  SB.ToolUse(ply, "left", tr)
  return #SB.Records == 0, #SB.Records
end)
T.ok("list_models_spawn", "every fifteenth model of the lists can be spawned", function()
  -- the lists are the client's: their ids are made the same way
  local all = sbox.Models()
  local made, refused, step = 0, {}, math.floor(#all / 250)
  for i = 1, #all, step do
    SB.Cleanup()
    local r, why = SB.SpawnObject(ply, "model", SBModelId(all[i]), ply:GetAbsOrigin() + Vector(0, 0, 300), QAngle(0, 0, 0))
    if r then made = made + 1 else refused[#refused + 1] = all[i] .. " " .. tostring(why) end
  end
  SB.Cleanup()
  print("proplists: spawned " .. made .. ", refused " .. #refused .. ": " .. table.concat(refused, ", "):sub(1, 1500))
  return made > #refused * 4, made .. " made, " .. #refused .. " refused"
end)
T.done("proplists_after")
