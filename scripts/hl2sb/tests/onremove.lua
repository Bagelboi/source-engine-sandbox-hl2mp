-- ENT:OnRemove (server): the entities, which the client gets before they go
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
OR = { calls = 0 }

local function create(offset)
  local e = CreateEntityByName("sent_example")
  e:SetAbsOrigin(ply:GetAbsOrigin() + offset)
  e:Spawn()
  e:VPhysicsGetObject():EnableMotion(false)
  return e
end

T.ok("onremove_setup", "entities with OnRemove", function()
  OR.plain = create(Vector(0, 0, 80))
  OR.plain.OnRemove = function(self)
    OR.calls = OR.calls + 1
    OR.valid = self == OR.plain and self:GetClassname()
    -- removing it again does nothing
    self:Remove()
  end
  OR.broken = create(Vector(24, 0, 90))
  OR.broken.OnRemove = function() OR.broken_ran = true; error("boom in OnRemove") end
  OR.again = create(Vector(-24, 0, 90))
  OR.again.OnRemove = function()
    local same = CreateEntityByName("sent_example")
    same:Spawn()
    OR.same = same
    local other = CreateEntityByName("info_target")
    other:Spawn()
    OR.other = other
  end
  return true
end)
T.done("onremove")
