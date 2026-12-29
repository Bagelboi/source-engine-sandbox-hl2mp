-- thrusters, wheels, balloons and the rest (server); powered_after.lua looks
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
SB.Cleanup()
ply:SnapEyeAngles(QAngle(35, 90, 0))

local base = ply:GetAbsOrigin()
local function at(x, y, z) return base + Vector(x, y, z) end
local function prop(id, pos) return assert(SB.SpawnObject(ply, "prop", id, pos, QAngle(0, 0, 0))).ent end
local function frozen(id, pos)
  local e = prop(id, pos)
  e:VPhysicsGetObject():EnableMotion(false)
  return e
end
local function hit(e, pos, normal) return { m_pEnt = e, endpos = pos, normal = normal } end
local function use(tool, tr, settings)
  local st = SB.State(ply)
  st.tool, st.picks = tool, {}
  st.settings[tool] = settings
  local ok, why = SB.ToolUse(ply, "left", tr)
  if not ok then print("tool " .. tool .. ": " .. tostring(why)) end
  return ok, SB.Records[#SB.Records]
end
PT = { at = at }

T.ok("thruster", "a thruster under a crate", function()
  local crate = prop("crate", at(-200, 0, 300))
  PT.lift = crate
  local ok, l = use("thruster", hit(crate, crate:GetAbsOrigin() - Vector(0, 0, 20), Vector(0, 0, -1)), { force = 1500 })
  PT.liftz = crate:GetAbsOrigin().z
  return ok and l.kind == "thruster" and IsValid(l.device)
end)
T.ok("wheel", "a wheel on the side of a frozen crate", function()
  local crate = frozen("crate", at(-200, 200, 100))
  local ok, l = use("wheel", hit(crate, crate:GetAbsOrigin() + Vector(0, 20, 0), Vector(0, 1, 0)), { model = "car" })
  if not ok then return false end
  PT.wheel = l.b
  local a = l.b:GetAbsAngles()
  PT.wheelAngles = Vector(a.x, a.y, a.z)
  SB.Power(ply, "wheelfwd", true)
  return true
end)
T.ok("balloon", "a balloon tied to a melon on the ground", function()
  local melon = prop("melon", at(-200, -200, 10))
  PT.melon = melon
  local ok, l = use("balloon", hit(melon, melon:GetAbsOrigin(), Vector(0, 0, 1)), { lift = 60, length = 64 })
  if not ok then return false end
  PT.balloon, PT.balloonz, PT.meltonz = l.b, l.b:GetAbsOrigin().z, melon:GetAbsOrigin().z
  return true
end)
T.ok("hoverball", "a hoverball on a melon in the air", function()
  local melon = prop("melon", at(-200, -300, 150))
  PT.hover = melon
  return (use("hoverball", hit(melon, melon:GetAbsOrigin() + Vector(0, 0, 9), Vector(0, 0, 1)), nil))
end)
T.ok("button_use", "+use on a button switches the dynamite", function()
  local wall = frozen("crate", at(-200, 400, 40))
  local ok, l = use("button", hit(wall, wall:GetAbsOrigin() + Vector(0, 0, 20), Vector(0, 0, 1)), { target = "dynamite" })
  if not ok then return false end
  local button = l.b
  local ok2, d = use("dynamite", hit(wall, wall:GetAbsOrigin() + Vector(20, 0, 0), Vector(1, 0, 0)), { damage = 100 })
  if not ok2 then return false end
  local bomb = d.b
  button:Use(ply, ply, 3, 0)
  return button:GetClassname() == "sb_button" and not IsValid(bomb), tostring(bomb)
end)
T.ok("light", "a light entity on a jar", function()
  local ok, l = use("light", hit(gEntList.FindEntityByClassname(NULL, "worldspawn"), at(-300, 0, 1), Vector(0, 0, 1)), { color = "red" })
  return ok and gEntList.FindEntityByClassname(NULL, "light_dynamic") ~= NULL
end)
T.ok("trail", "a trail on a prop", function()
  local ok = use("trail", hit(PT.melon, PT.melon:GetAbsOrigin(), Vector(0, 0, 1)), nil)
  return ok and gEntList.FindEntityByClassname(NULL, "env_spritetrail") ~= NULL
end)
T.ok("placed_one_undo", "undo takes a part and its joint together", function()
  local crate = frozen("crate", at(-200, 500, 100))
  local before = #SB.Records
  local ok, l = use("thruster", hit(crate, crate:GetAbsOrigin() - Vector(0, 0, 20), Vector(0, 0, -1)), nil)
  local part = l.b
  SB.Undo(ply)
  return ok and #SB.Records == before and not IsValid(part), #SB.Records - before
end)
T.ok("part_needs_prop", "a thruster is not put on the world", function()
  local world = gEntList.FindEntityByClassname(NULL, "worldspawn")
  local n = #SB.Records
  local ok = use("thruster", hit(world, at(-300, 100, 0), Vector(0, 0, 1)), nil)
  return not ok and #SB.Records == n
end)
T.done("powered")

ply:Weapon_Switch(ply:HasNamedPlayerItem("weapon_toolgun"))
SB.State(ply).tool = "thruster"
SB.State(ply).settings.thruster = nil
