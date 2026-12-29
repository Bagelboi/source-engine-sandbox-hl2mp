-- run after the runner has tried lua_dofile_cl on bytecode and an outside file
include("testlib_load.lua")
local T = LUATEST
T.eq("cpp_bytecode_not_run", nil, function() return LUATEST_BYTECODE_RAN end)
T.eq("cpp_outside_not_run", nil, function() return LUATEST_OUTSIDE_RAN end)
T.done("after")
