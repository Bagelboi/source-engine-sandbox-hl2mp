-- +attack is held, the aim still (client)
include("testlib_load.lua")
local T = LUATEST

T.ok("ragdoll_beam_end", "the client ends the beam on the ragdoll where the player aims", function()
  local ply = _R.CBasePlayer.GetLocalPlayer()
  local _, _, point = sbox.PhysgunGrab()
  local forward = Vector()
  mathlib.AngleVectors(ply:EyeAngles(), forward)
  local to = point - ply:Weapon_ShootPosition()
  local off = (to - forward * to:Dot(forward)):Length()
  return off < 3, off
end)
T.done("fixes_ragdoll_client")
