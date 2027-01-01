-- a moment after face.lua: the AI has not relaxed the faces
include("testlib_load.lua")
local T = LUATEST
T.ok("held", "every face is still as it was posed", function()
  for _, k in ipairs({ "npc", "ragdoll", "figure" }) do
    local jaw, smile = FACE[k]:GetFlexWeight("jaw_drop"), FACE[k]:GetFlexWeight("smile")
    if jaw ~= 1 or math.abs(smile - 0.5) > 0.01 then return false, k .. " " .. jaw .. " " .. smile end
  end
  return true
end)
T.ok("cleared", "ClearFlex lets go", function()
  for _, k in ipairs({ "npc", "ragdoll", "figure" }) do
    FACE[k]:ClearFlex()
    if FACE[k]:GetFlexWeight("jaw_drop") ~= 0 then return false, k end
  end
  return true
end)
SB.Cleanup()
-- not in the records: it would stand in the way of the tests that follow
UTIL.Remove(FACE.figure)
FACE = nil
T.done("face_after")
