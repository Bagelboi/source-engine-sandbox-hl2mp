include("testlib_load.lua")
local T = LUATEST

T.eq("version", "Lua 5.1", function() return _VERSION end)
T.eq("bit", 3, function() return require("bit").bor(1, 2) end)
T.eq("no_os", nil, function() return os end)
T.eq("no_io", nil, function() return io end)
T.eq("no_loadlib", nil, function() return package.loadlib end)
T.eq("no_cpath", "", function() return package.cpath end)
T.eq("two_loaders", 2, function() return #package.loaders end)
T.ok("debug_trimmed", "only traceback and getinfo", function()
  local names = {}
  for k in pairs(debug) do names[#names + 1] = k end
  table.sort(names)
  local list = table.concat(names, " ")
  return list == "getinfo traceback" and package.loaded.debug == debug, list
end)
T.ok("registry_hidden", "_R is a copy without _LOADED", function()
  return _R._LOADED == nil and _R._R == nil and _R ~= _G
end)

if T.phase == "map1" then
  T.eq("state_fresh", nil, function() return LUATEST_MARK end)
  LUATEST_MARK = 1
else
  T.eq("state_reset", nil, function() return LUATEST_MARK end)
end

---------------------------------------------------------------- bytecode ------
local binary = "binary chunks are not allowed"
local dumped = string.dump(function() LUATEST_BYTECODE_RAN = true end)
local function pieces(list)
  local i = 0
  return function() i = i + 1; return list[i] end
end

T.eq("dump_is_bytecode", "\27Lua", function() return dumped:sub(1, 4) end)
T.refused("bytecode_loadstring", binary, function() return loadstring(dumped) end)
T.refused("bytecode_load_whole", binary, function() return load(pieces({ dumped })) end)
T.refused("bytecode_load_pieces", binary, function()
  return load(pieces({ dumped:sub(1, 1), dumped:sub(2, 3), dumped:sub(4) }))
end)
T.refused("bytecode_loadfile", binary, function() return loadfile("lua/tests/_bytecode.lua") end)
T.raises("bytecode_dofile", binary, function() return dofile("lua/tests/_bytecode.lua") end)
T.raises("bytecode_require", binary, function() return require("lua_test_bytecode") end)
T.ok("bytecode_include", "does not run", function()
  include("_bytecode.lua")
  return LUATEST_BYTECODE_RAN == nil
end)

------------------------------------------------------------------ paths -------
local gamedir = package.path:match("^(.*)[\\/]lua[\\/]includes[\\/]modules[\\/]%?%.lua;?$")
T.ok("gamedir_known", "game directory from package.path", function() return gamedir ~= nil, package.path end)
gamedir = gamedir or "?"

local denied = "access denied"
local outside = {
  plain        = "lua_test_outside.lua",
  dotdot       = "lua/../lua_test_outside.lua",
  backslash    = "lua\\tests\\..\\..\\lua_test_outside.lua",
  mixedcase    = "LuA\\..\\LUA_TEST_OUTSIDE.LUA",
  absolute     = gamedir .. "\\lua_test_outside.lua",
  absdotdot    = gamedir .. "\\lua\\..\\lua_test_outside.lua",
  absforward   = (gamedir .. "/lua_test_outside.lua"):gsub("\\", "/"),
  above        = "lua/../../hl2sb/lua_test_outside.lua",
  windows      = "C:\\Windows\\win.ini",
  unc          = "\\\\localhost\\c$\\lua\\x.lua",
  unc_forward  = "//localhost/c$/lua/x.lua",
  device       = "\\\\?\\" .. gamedir .. "\\lua\\tests\\included.lua",
  driverel     = "c:lua\\tests\\included.lua",
  rooted       = "\\lua\\tests\\included.lua",
  stream       = "lua\\tests\\included.lua::$DATA",
  trailingdot  = "lua\\tests\\.. \\..\\lua_test_outside.lua",
  notlua       = "lua/../gameinfo.txt",
  nonlua_inside= "lua/tests/manifest.txt",
}
for name, path in pairs(outside) do
  T.refused("outside_" .. name, denied, function() return loadfile(path) end)
end
T.raises("outside_dofile", denied, function() return dofile("lua_test_outside.lua") end)
T.refused("stdin_loadfile", denied, function() return loadfile() end)
T.raises("stdin_dofile", denied, function() return dofile() end)
T.ok("outside_require", "not found through a changed package.path", function()
  local saved = package.path
  package.path = gamedir .. "\\?.lua;.\\?.lua;C:\\Windows\\?.ini"
  local ok, err = pcall(require, "lua_test_outside")
  local ok2 = pcall(require, "win")
  package.path = saved
  return not ok and not ok2 and LUATEST_OUTSIDE_RAN == nil, err
end)
T.ok("outside_include", "does not run", function()
  include("../../lua_test_outside.lua")
  return LUATEST_OUTSIDE_RAN == nil
end)
-- with a C function as the caller there is no script folder to resolve against
T.ok("include_from_c", "no crash, nothing runs", function()
  LUATEST_INCLUDED = nil
  pcall(include, "included.lua")
  return LUATEST_INCLUDED == nil
end)

------------------------------------------------------------------ allowed -----
T.eq("require_module", 42, function() return require("lua_test_module").answer end)
T.eq("include_relative", 1, function()
  LUATEST_INCLUDED = nil
  include("included.lua")
  return LUATEST_INCLUDED
end)
T.ok("include_dotdot_inside", "runs", function()
  LUATEST_INCLUDED = nil
  include("../tests/included.lua")
  return LUATEST_INCLUDED == 1
end)
-- the case of names only matters where the file system is not Windows'
local relative = gamedir:sub(1, 1) == "/" and "lua/tests\\included.lua" or "LUA/Tests\\included.lua"
T.ok("loadfile_relative", "loads", function() return loadfile(relative) ~= nil end)
T.ok("loadfile_absolute", "loads", function() return loadfile(gamedir .. "\\lua\\tests\\included.lua") ~= nil end)

T.done("base")
