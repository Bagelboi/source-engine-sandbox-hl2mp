include("testlib_load.lua")
local T = LUATEST
ORC = { calls = 0 }

T.ok("onremove_client_setup", "the client's entities get OnRemove", function()
  local found = 0
  for i = 0, 2047 do
    local e = sbox.EntityByIndex(i)
    if e ~= NULL and e:GetClassname() == "sent_example" then
      found = found + 1
      e.OnRemove = function(self)
        ORC.calls = ORC.calls + 1
        if ORC.calls == 1 then error("boom in client OnRemove") end
      end
    end
  end
  ORC.found = found
  return found >= 3, found
end)
T.done("onremove_client")
