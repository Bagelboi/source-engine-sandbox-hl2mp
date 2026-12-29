include("testlib_load.lua")
local T = LUATEST

T.ok("engine", "server engine calls", function()
  return engine.GetMaxClients == nil and engine.GetEntityCount() > 0 and engine.IsMapValid("dm_lockdown") ~= 0
    and engine.Time() > 0 and engine.IsDedicatedServer() == false, engine.GetEntityCount()
end)
T.ok("engine_gamedir", "ends in hl2sb", function()
  local dir = engine.GetGameDir()
  return dir:lower():match("hl2sb$") ~= nil, dir
end)
T.raises("engine_client_index", "not a player index", function() engine.GetClientConVarValue(9999, "name") end)
T.ok("filesystem", "write, read back, remove", function()
  filesystem.CreateDirHierarchy("lua/tests", "MOD")
  local f = filesystem.Open("lua/tests/_scratch.txt", "w", "MOD")
  filesystem.Write("hello file", f)
  filesystem.Close(f)
  f = filesystem.Open("lua/tests/_scratch.txt", "r", "MOD")
  local n, text = filesystem.Read(100000, f)
  local size = filesystem.Size(f)
  filesystem.Close(f)
  filesystem.RemoveFile("lua/tests/_scratch.txt", "MOD")
  return n == 10 and size == 10 and text == "hello file" and not filesystem.FileExists("lua/tests/_scratch.txt", "MOD"), text
end)
T.ok("stringtable", "downloadables can be listed", function()
  local t = networkstringtable.FindTable("downloadables")
  return t ~= nil and t:GetNumStrings() >= 0, tostring(t)
end)
T.done("engine")
