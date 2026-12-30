-- the runner has asked for two player models, one right after the other (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)
local wanted = "models/player/humans/group03/female_01.mdl"

T.eq("model_changed_at_once", wanted, function() return ply:GetModelName():lower() end)
T.eq("model_kept_on_respawn", wanted, function() ply:Spawn() return ply:GetModelName():lower() end)
T.done("fixes_model")
