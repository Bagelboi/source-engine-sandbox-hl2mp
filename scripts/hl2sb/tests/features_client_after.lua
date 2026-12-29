include("testlib_load.lua")
local T = LUATEST

T.eq("icon_drawn", "ready", function() return sbox.IconState("models/props_c17/oildrum001.mdl") end)
T.eq("icon_failed", "failed", function() return sbox.IconState("models/no/such_model.mdl") end)
T.done("features_client_after")
