-- saving, loading and the duplicator (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
ply:Spawn()
SB.Cleanup()
ply:SnapEyeAngles(QAngle(35, 0, 0))

local base = ply:GetAbsOrigin()
local function at(x, y, z) return base + Vector(x, y, z) end
local function prop(id, pos) return assert(SB.SpawnObject(ply, "prop", id, pos, QAngle(0, 0, 0))).ent end
local function welds()
  local n, last = 0, nil
  for _, r in ipairs(SB.Records) do
    if r.t == "link" and r.kind == "weld" then n, last = n + 1, r end
  end
  return n, last
end
local path = SB.SavePath("luatest")

T.ok("save_weld", "two welded crates and a thruster are written", function()
  local a, b = prop("crate", at(200, 0, 30)), prop("melon", at(200, 45, 30))
  a:VPhysicsGetObject():EnableMotion(false)
  SB.Paint(b, "blue", 255)
  assert(SB.Link(ply, "weld", a, b, a:WorldSpaceCenter(), b:WorldSpaceCenter()))
  local ok, why = SB.Save(ply, "luatest")
  return ok and filesystem.FileExists(path, "MOD"), tostring(why)
end)
T.ok("load_weld", "after a clean up they come back welded", function()
  SB.Cleanup()
  local ok, why = SB.Load(ply, "luatest")
  local n, weld = welds()
  return ok and n == 1 and weld.a:VPhysicsGetObject() and not weld.a:VPhysicsGetObject():IsMotionEnabled()
    and weld.b.sb_color == "blue" and (weld.a:GetAbsOrigin() - at(200, 0, 30)):Length() < 1, tostring(why)
end)
T.ok("undo_load", "one undo takes the whole load away", function()
  SB.Undo(ply)
  return #SB.Records == 0, #SB.Records
end)
T.ok("bad_names", "names that are not plain are refused", function()
  return SB.SavePath("../x") == nil and SB.SavePath("a.b") == nil and SB.SavePath("a/b") == nil
    and SB.SavePath("con") == nil and SB.SavePath("") == nil and not SB.Load(ply, "..\\x")
end)
T.ok("file_is_data", "lines of a file are checked, never run", function()
  SB_LUATEST_RAN = nil
  local snap = SB.Decode("HL2SBSAVE 1\nSB_LUATEST_RAN = true\n" ..
    "obj cat=prop id=nothing pos=0,0,0 ang=0,0,0\nobj cat=npc id=npc_citizen pos=0,0,0 ang=0,0,0\n" ..
    "obj cat=prop id=crate pos=1e99,0,0 ang=0,0,0\nobj cat=prop id=crate pos=nan,0,0 ang=0,0,0\n" ..
    "link kind=nothing a=1 b=2 pa=0,0,0 pb=0,0,0 ax=0,0,0\n")
  return SB_LUATEST_RAN == nil and #snap.links == 0 and #snap.objs == 0, #snap.objs
end)
T.ok("bad_links", "links without an axis or a part are not made", function()
  -- a zero axis made the physics crash the game
  local where = string.format("%.0f,%.0f,%.0f", base.x + 200, base.y, base.z + 30)
  local next_ = string.format("%.0f,%.0f,%.0f", base.x + 200, base.y + 60, base.z + 30)
  local zero = " pa=0,0,0 pb=0,0,0 ax=0,0,0\n"
  local snap = SB.Decode("HL2SBSAVE 1\nobj cat=prop id=crate pos=" .. where .. " ang=0,0,0\n" ..
    "obj cat=prop id=crate pos=" .. next_ .. " ang=0,0,0\n" ..
    "link kind=wheel a=1 b=2" .. zero .. "link kind=axis a=1 b=2" .. zero .. "link kind=thruster a=1 b=2" .. zero ..
    "link kind=balloon a=1 b=0" .. zero .. "link kind=hover a=1 b=0" .. zero .. "link kind=light a=1 b=0" .. zero ..
    "link kind=weld a=1 b=2 pa=9000,0,0 pb=0,0,0 ax=0,0,0\n" ..
    "link kind=rope a=1 b=2 pa=0,0,0 pb=0,-60,0 ax=0,0,0\nlink kind=elastic a=1 b=2 pa=0,0,0 pb=0,-60,0 ax=0,0,0\n")
  local made, failed = SB.Restore(ply, snap)
  local links = 0
  for _, r in ipairs(SB.Records) do if r.t == "link" then links = links + 1 end end
  SB.Cleanup()
  return made == 2 and failed == 8 and links == 0, made .. " " .. failed .. " " .. links
end)
T.ok("load_limit", "a load stays within the limits", function()
  local var = cvar.FindVar("sbox_maxprops")
  var:SetValue("1")
  SB.Load(ply, "luatest")
  local n = 0
  for _, r in ipairs(SB.Records) do if r.t == "obj" then n = n + 1 end end
  var:SetValue("500")
  SB.Cleanup()
  return n == 1, n
end)
T.ok("duplicator", "a welded pair is copied and pasted welded", function()
  local a, b = prop("crate", at(200, 0, 30)), prop("melon", at(200, 45, 30))
  assert(SB.Link(ply, "weld", a, b, a:WorldSpaceCenter(), b:WorldSpaceCenter()))
  local st = SB.State(ply)
  st.tool = "duplicator"
  SB.ToolUse(ply, "right", { m_pEnt = a, endpos = a:GetAbsOrigin(), normal = Vector(0, 0, 1) })
  local world = gEntList.FindEntityByClassname(NULL, "worldspawn")
  SB.ToolUse(ply, "left", { m_pEnt = world, endpos = at(200, -200, 0), normal = Vector(0, 0, 1) })
  local n, weld = welds()
  return n == 2 and weld.a ~= a and math.abs((weld.a:GetAbsOrigin() - weld.b:GetAbsOrigin()):Length() - 45) < 2,
    n
end)
filesystem.RemoveFile(path, "MOD")
SB.Cleanup()
SB.State(ply).tool = "weld"
T.done("save")
