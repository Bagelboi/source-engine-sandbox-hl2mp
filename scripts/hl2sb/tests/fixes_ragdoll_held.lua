-- +attack is held (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

local ent, object, point = sbox.PhysgunGrab(ply)
T.ok("ragdoll_grabs_head", "the physics object of the head is held, where the beam meets it", function()
  local head = (ent:GetBonePosition(ent:LookupBone("ValveBiped.Bip01_Head1")))
  local off = (sbox.PhysicsPositions(ent)[object + 1] - head):Length()
  return ent == FIX_RAGDOLL and off < 1 and (point - head):Length() < 8,
         "object " .. object .. ", " .. off .. " from the head bone, point " .. (point - head):Length()
end)
T.done("fixes_ragdoll_held")
