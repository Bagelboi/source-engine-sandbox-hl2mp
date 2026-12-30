include("testlib_load.lua")
local T = LUATEST

T.ok("onremove_called", "once, with the entity itself", function()
  return OR.calls == 1 and OR.valid == "sent_example" and OR.plain == NULL, OR.calls .. " " .. tostring(OR.valid)
end)
T.ok("onremove_error", "an error does not stop the removal", function()
  return OR.broken_ran and OR.broken == NULL, tostring(OR.broken)
end)
T.ok("onremove_same_class", "the class cannot be spawned from its own OnRemove", function()
  return OR.same ~= nil and OR.same == NULL, tostring(OR.same)
end)
T.ok("onremove_other_class", "another class can", function()
  return OR.other ~= nil and OR.other ~= NULL, tostring(OR.other)
end)
T.ok("onremove_later", "and the same class afterwards", function()
  local e = CreateEntityByName("sent_example")
  e:Spawn()
  local ok = e ~= NULL and type(e.Initialize) == "function"
  -- left for the map change, which removes it with the level
  e.OnRemove = function() print("@@ONREMOVE at level end") end
  return ok
end)
T.done("onremove_after")
