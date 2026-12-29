-- spawning any installed model: the index, ids, box physics, effects (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
ply:SnapEyeAngles(QAngle(30, ply:EyeAngles().y, 0))
SB.Cleanup()

local CRATE = "models/props_junk/wood_crate001a.mdl"
local BOXED = "models/props_lab/headcrabprep.mdl"        -- no collision data
local HUGE = "models/props_combine/combine_citadel001b.mdl"
local FLATMODEL = "models/perftest/rocksground01c.mdl"
local PERSON = "models/humans/group01/male_07.mdl"

local function request(line)
  SB.NextRequest[ply:entindex()] = nil
  return SB.Request(ply, line)
end
local function newest() return SB.Records[#SB.Records] end
local function spawn(model, skin)
  local ok, why = request("spawn model " .. SBModelId(model, skin))
  if not ok then error(why or "not spawned", 0) end
  return newest()
end

T.ok("model_index", "the installed models, sorted, without the broken one", function()
  local list = sbox.Models()
  local set = {}
  for i, m in ipairs(list) do
    if not m:find("^models/.+%.mdl$") or set[m] then return false, m end
    set[m] = true
  end
  return #list > 1500 and set[CRATE] and set[PERSON] and not set["models/humans/group03m/female_01.mdl"], #list
end)
T.ok("model_ids", "a model's id names it, others name nothing", function()
  local id = SBModelId(CRATE, "1", "B01")
  local key, skin, body = SBParseModelId(id)
  return #id <= 32 and sbox.FindModel(key) == CRATE and skin == "1" and body == "B01" and
    sbox.FindModel("m00000000") == nil and sbox.FindModel("models") == nil and SBParseModelId("m0123") == nil and
    SBParseModelId(key .. ".x") == nil, id
end)
T.ok("model_unknown", "an id of no installed model is refused", function()
  local n = #SB.Records
  return not request("spawn model m00000000") and not request("spawn model crate") and #SB.Records == n
end)
T.ok("model_prop", "a model with collision data is a physics prop", function()
  local r = spawn(CRATE)
  return r.cat == "prop" and r.ent:GetClassname() == "prop_physics" and r.ent:VPhysicsGetObject() ~= nil
end)
T.ok("model_ragdoll", "a person is a ragdoll", function()
  local r = spawn(PERSON)
  return r.cat == "ragdoll" and r.ent:GetClassname() == "prop_ragdoll", r.cat
end)
T.ok("model_box", "a model without collision data gets a box of its bounds", function()
  local r = spawn(BOXED)
  local p = r.ent:VPhysicsGetObject()
  LUATEST_BOX = r.ent
  LUATEST_BOXZ = r.ent:GetAbsOrigin().z + 200
  if not p then return false, "no body" end
  r.ent:Teleport(r.ent:GetAbsOrigin() + Vector(0, 0, 200), QAngle(0, 0, 0), Vector(0, 0, 0))
  p:Wake()
  return r.cat == "prop" and r.ent:GetClassname() == "prop_physics" and p:IsMotionEnabled() and p:IsGravityEnabled(),
    r.cat .. " " .. r.ent:GetClassname() .. " " .. tostring(p:GetMass())
end)
T.ok("model_flat", "a flat model is an effect", function()
  local r = spawn(FLATMODEL)
  return r.cat == "effect" and r.ent:GetClassname() == "sb_effect", r.cat
end)
T.ok("model_huge", "a far too large one too: no body, no collision, it stays", function()
  local r = spawn(HUGE)
  LUATEST_EFFECT = r.ent
  LUATEST_EFFECTPOS = r.ent:GetAbsOrigin()
  return r.cat == "effect" and r.ent:VPhysicsGetObject() == nil and r.ent:GetSolid() == 0, r.cat
end)
T.ok("effect_limit", "effects have a limit of their own", function()
  local var = cvar.FindVar("sbox_maxeffects")
  var:SetValue("2")
  local ok, why = request("spawn model " .. SBModelId(FLATMODEL))
  var:SetValue("100")
  return not ok and tostring(why):find("effect") ~= nil, tostring(why)
end)
T.ok("limits", "the raised limits", function()
  return cvar.FindVar("sbox_maxprops"):GetInt() == 500 and cvar.FindVar("sbox_maxragdolls"):GetInt() == 32,
    cvar.FindVar("sbox_maxprops"):GetInt()
end)
T.ok("undo_effect", "undo removes an effect", function()
  local r = spawn(FLATMODEL)
  local ok = request("undo")
  return ok and not IsValid(r.ent)
end)
T.done("proplists")
