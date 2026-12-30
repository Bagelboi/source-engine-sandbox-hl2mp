-- some seconds with AI off (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.ok("ai_off_no_shot", "an armed NPC facing an enemy has not fired", function()
  local clip = select(2, sbox.NPCWeapon(FIX_SHOOTER))
  return clip == FIX_CLIP, FIX_CLIP .. " -> " .. clip
end)
T.eq("npc_weapon_gone_after_cleanup", false, function()
  SB.Cleanup()
  return IsValid(gEntList.FindEntityByClassname(NULL, "weapon_annabelle"))
end)
SB.Actions.ai.fn(ply, { "0" })
T.done("fixes_npc_after")
