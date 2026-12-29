-- scripted entities and weapons (server). The runner has done "ent_create prop_example".
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

local function create(name, offset)
  local e = CreateEntityByName(name)
  e:SetAbsOrigin(ply:GetAbsOrigin() + offset)
  e:Spawn()
  return e
end

T.ok("prop_example", "spawned by ent_create with the model its script sets", function()
  local e = gEntList.FindEntityByClassname(NULL, "prop_example")
  return e ~= NULL and e:GetModelName() == "models/props_junk/wood_crate001a.mdl" and type(e.StartTouch) == "function",
    tostring(e) .. " " .. (e ~= NULL and e:GetModelName() or "")
end)
T.ok("example_entity", "a new script loads, its methods and physics object work", function()
  local e = create("sent_example", Vector(0, 0, 100))
  -- held in the air: falling on the player again and again, it could kill them
  e:VPhysicsGetObject():EnableMotion(false)
  return e.touches == 0 and e.physics ~= nil and e:GetModelName() == "models/props_junk/watermelon01.mdl", e:GetModelName()
end)
T.ok("addon_entity", "an entity from an addon folder", function()
  local e = create("sent_lua_test_addon", Vector(0, 0, 60))
  return e.from_addon == true, tostring(e.from_addon)
end)
T.ok("broken_entity", "errors in callbacks leave the game running", function()
  local e = create("lua_test_broken", Vector(0, 0, 60))
  return e:IsValid(), tostring(e)
end)
T.ok("remove_in_callback", "an entity removing itself in Initialize-time code", function()
  local e = create("sent_example", Vector(0, 0, 140))
  e.Think = function(self) self:Remove(); LUATEST_REMOVED = not self:IsValid() end
  e:SetNextThink(gpGlobals.curtime())
  return true
end)
T.ok("trigger_setup", "a scripted trigger around the player", function()
  local t = CreateEntityByName("trigger_scripted")
  t:KeyValue("spawnflags", "1")
  t:SetAbsOrigin(ply:GetAbsOrigin())
  t:Spawn()
  t.StartTouch = function(self, other) if other == ply then LUATEST_TRIGGERED = true end end
  t:SetSize(Vector(-64, -64, -8), Vector(64, 64, 96))
  t:SetSolid(2)
  t:AddSolidFlags(12)
  return t:GetClassname() == "trigger_scripted", t:GetClassname()
end)
T.ok("broken_weapon", "a weapon whose script errors can be given", function()
  local w = ply:GiveNamedItem("lua_test_badweapon")
  ply:Weapon_Switch(w)
  return true
end)
T.ok("example_weapon", "a new script-only weapon loads with its own values", function()
  ply:GiveNamedItem("weapon_example")
  local w = ply:HasNamedPlayerItem("weapon_example")
  return w ~= NULL and w.m_iClip1 == 30 and w:GetPrintName() == "Example Blaster", tostring(w) .. " " .. w.m_iClip1
end)
T.ok("give_weapon", "the scripted weapon is given, deployed and loaded", function()
  ply:GiveNamedItem("weapon_hl2mpbase_scriptedweapon")
  local w = ply:HasNamedPlayerItem("weapon_hl2mpbase_scriptedweapon")
  ply:GiveAmmo(12, "357")
  ply:Weapon_Switch(w)
  return ply:GetActiveWeapon() == w and w.m_iClip1 == 6, tostring(w) .. " " .. w.m_iClip1
end)
T.done("scripted")
