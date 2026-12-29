include("testlib_load.lua")
local T = LUATEST

T.eq("version", "Lua 5.1", function() return _VERSION end)
T.eq("bit", 3, function() return require("bit").bor(1, 2) end)
T.eq("server_has_io", "table", function() return type(io) end)
T.ok("script_dirs_ran", "_GAME is set", function() return _GAME == true end)

if T.phase == "map1" then
  T.eq("state_fresh", nil, function() return LUATEST_MARK end)
  LUATEST_MARK = 1
else
  T.eq("state_reset", nil, function() return LUATEST_MARK end)
end

-- Real bytecode for the client tests. The server state may still load it, which
-- shows that the file is good and the client refusal means something.
local chunk = string.dump(function() LUATEST_BYTECODE_RAN = true; return "bytecode-ran" end)
local function write(path)
  local f = assert(io.open(path, "wb"))
  f:write(chunk)
  f:close()
end
T.eq("bytecode_control", "bytecode-ran", function()
  write("hl2sb/lua/tests/_bytecode.lua")
  write("hl2sb/lua/includes/modules/lua_test_bytecode.lua")
  local result = assert(loadfile("hl2sb/lua/tests/_bytecode.lua"))()
  LUATEST_BYTECODE_RAN = nil
  return result
end)

T.done("base")
