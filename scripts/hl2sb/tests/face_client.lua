-- the client sees the faces, and can pose them for itself
include("testlib_load.lua")
local T = LUATEST
local seen = {}
for i = 2, 2048 do
  local e = sbox.EntityByIndex(i)
  if IsValid(e) and e:GetFlexNum() > 0 and e:GetFlexWeight("jaw_drop") and e:GetFlexWeight("jaw_drop") > 0.95 then
    seen[#seen + 1] = e
  end
end
T.eq("client_sees", 3, function() return #seen end)
T.ok("client_poses", "a client's own pose, and letting go of it", function()
  local e = seen[1]
  local set = e:SetFlexWeight("jaw_drop", 0.25)
  local mine = e:GetFlexWeight("jaw_drop")
  e:SetFlexWeight("jaw_drop", nil)
  return set and mine == 0.25 and e:GetFlexWeight("jaw_drop") > 0.95, mine .. " " .. e:GetFlexWeight("jaw_drop")
end)
T.done("face_client")
