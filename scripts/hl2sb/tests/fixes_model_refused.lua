-- the runner has asked for a model that does not exist (server)
include("testlib_load.lua")
local T = LUATEST
local ply = UTIL.PlayerByIndex(1)

T.eq("model_unknown_refused", "models/player/humans/group03/female_01.mdl",
     function() return ply:GetModelName():lower() end)
T.done("fixes_model_refused")
