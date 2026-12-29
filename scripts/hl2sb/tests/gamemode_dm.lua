-- after "gamemode deathmatch" and a map load
include("testlib_load.lua")
local T = LUATEST
T.eq("dm_name", "Deathmatch", function() return _GAMEMODE.Name end)
if not _CLIENT then
  local ply = UTIL.PlayerByIndex(1)
  T.ok("dm_loadout", "pistol and gravity gun, no sandbox additions", function()
    return IsValid(ply:HasNamedPlayerItem("weapon_pistol")) and IsValid(ply:HasNamedPlayerItem("weapon_physcannon"))
      and not IsValid(ply:HasNamedPlayerItem("weapon_physgun"))
  end)
end
T.done("gamemode_dm")
