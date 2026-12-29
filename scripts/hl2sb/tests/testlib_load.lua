-- include() resolves names next to the calling script, loadfile() does not
local source = debug.getinfo(1, "S").source:sub(2)
LUATEST = assert(loadfile((source:gsub("testlib_load%.lua$", "testlib.lua"))))()
