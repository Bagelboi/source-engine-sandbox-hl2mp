-- the tool gun: set things up (server); tools_after.lua looks at what became of
-- them
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
ply:SnapEyeAngles(QAngle(35, 0, 0))
SB.Cleanup()

local base = ply:GetAbsOrigin()
local function at(x, y, z) return base + Vector(x, y, z) end
local function prop(id, pos)
  return assert(SB.SpawnObject(ply, "prop", id, pos, QAngle(0, 0, 0))).ent
end
local function frozen(id, pos)
  local e = prop(id, pos)
  e:VPhysicsGetObject():EnableMotion(false)
  return e
end
local function hit(e, pos, normal)
  return { m_pEnt = e, endpos = pos or e:WorldSpaceCenter(), normal = normal or Vector(0, 0, 1) }
end
local function use(tool, a, b, settings)
  local st = SB.State(ply)
  st.tool = tool
  st.picks = {}
  st.settings[tool] = settings
  SB.ToolUse(ply, "left", a)
  if b then return SB.ToolUse(ply, "left", b) end
end
TT = { prop = prop, frozen = frozen, hit = hit, use = use, at = at }

T.ok("toolgun_loadout", "the sandbox loadout has the tool gun", function()
  return IsValid(ply:HasNamedPlayerItem("weapon_toolgun"))
end)
T.ok("weld_made", "a weld between a frozen and a loose melon", function()
  TT.weldA, TT.weldB = frozen("melon", at(200, 0, 200)), prop("melon", at(200, 40, 200))
  return use("weld", hit(TT.weldA), hit(TT.weldB)), #SB.Records
end)
T.ok("axis_made", "a hinge about a vertical face", function()
  TT.axisA, TT.axisB = frozen("melon", at(200, 100, 200)), prop("melon", at(240, 100, 200))
  return use("axis", hit(TT.axisA, nil, Vector(0, 1, 0)), hit(TT.axisB), { nocollide = "1", friction = 0 })
end)
T.ok("nocollide_made", "a collision pair", function()
  local a, b = frozen("crate", at(200, -200, 100)), prop("melon", at(200, -200, 180))
  TT.ncB = b
  return use("nocollide", hit(a), hit(b))
end)
T.ok("remover", "the remover takes a prop and what joins it", function()
  local a, b = frozen("melon", at(200, 200, 200)), prop("melon", at(200, 230, 200))
  use("weld", hit(a), hit(b))
  local n = #SB.Records
  SB.State(ply).tool = "remover"
  SB.ToolUse(ply, "left", hit(a))
  return not IsValid(a) and IsValid(b) and #SB.Records == n - 2, #SB.Records - n
end)
T.ok("npc_tool", "the NPC spawner makes the chosen NPC", function()
  SB.State(ply).tool = "npc"
  SB.State(ply).settings.npc = { npc = "headcrab" }
  local ok = SB.ToolUse(ply, "left")
  local r = SB.Records[#SB.Records]
  local good = ok and r.ent:GetClassname() == "npc_headcrab"
  SB.Remove(r)
  return good
end)
T.ok("tool_refused", "unknown tools and settings are refused, numbers clamped", function()
  local function request(s) return SB.Request(ply, s) end
  local a = request("tool nothing")
  local b = request("set weld nothing 1")
  local c = request("set weld nocollide yes")
  local d = request("set weld forcelimit 99999999")
  return not (a or b or c) and d and SB.Config(ply, "weld").forcelimit == 100000, SB.Config(ply, "weld").forcelimit
end)
T.ok("target_refused", "players cannot be joined, the world alone neither", function()
  local world = gEntList.FindEntityByClassname(NULL, "worldspawn")
  local n = #SB.Records
  use("weld", hit(world, base), hit(world, base))
  use("weld", hit(ply), hit(TT.weldB))
  return #SB.Records == n, #SB.Records - n
end)

T.ok("rope_made", "a rope from a frozen melon to a loose one", function()
  TT.ropeA, TT.ropeB = frozen("melon", at(200, 300, 200)), prop("melon", at(200, 340, 200))
  return use("rope", hit(TT.ropeA, TT.ropeA:GetAbsOrigin()), hit(TT.ropeB, TT.ropeB:GetAbsOrigin()),
             { addlength = 0, rigid = "0", width = 2 })
end)
T.ok("elastic_made", "a spring from a frozen melon to a loose one", function()
  TT.elA, TT.elB = frozen("melon", at(200, -300, 200)), prop("melon", at(200, -300, 180))
  return use("elastic", hit(TT.elA, TT.elA:GetAbsOrigin()), hit(TT.elB, TT.elB:GetAbsOrigin()),
             { constant = 500, damping = 3, width = 2 })
end)
T.ok("ballsocket_made", "a ball socket", function()
  TT.ballA, TT.ballB = frozen("melon", at(200, 400, 200)), prop("melon", at(230, 400, 200))
  return use("ballsocket", hit(TT.ballA), hit(TT.ballB))
end)
T.ok("colour", "the colour tool paints", function()
  SB.State(ply).tool = "colour"
  SB.ToolUse(ply, "left", hit(TT.weldA))
  return TT.weldA.sb_color == "red", tostring(TT.weldA.sb_color)
end)
T.ok("freeze", "the freeze tool stops a prop", function()
  local e = prop("melon", at(200, 500, 200))
  TT.frozenByTool = e
  SB.State(ply).tool = "physprop"
  SB.ToolUse(ply, "left", hit(e))
  return not e:VPhysicsGetObject():IsMotionEnabled()
end)
T.ok("constraint_limit", "the constraint limit stops the next one", function()
  local var = cvar.FindVar("sbox_maxconstraints")
  var:SetValue("0")
  local n = #SB.Records
  use("weld", hit(TT.weldA), hit(TT.ropeA))
  var:SetValue("200")
  return #SB.Records == n
end)

-- for the real trigger pull that follows: a crate in front of the player
ply:SnapEyeAngles(QAngle(35, 0, 0))
TT.aim = frozen("crate", at(90, 0, 20))
ply:Weapon_Switch(ply:HasNamedPlayerItem("weapon_toolgun"))
SB.State(ply).tool = "weld"
SB.State(ply).picks = {}
T.done("tools")
