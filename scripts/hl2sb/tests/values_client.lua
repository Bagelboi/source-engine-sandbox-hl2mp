include("testlib_load.lua")
local T = LUATEST

T.ok("engine", "client engine calls", function()
  local w, h = engine.GetScreenSize()
  return engine.IsInGame() and w > 0 and h > 0 and engine.GetMaxClients() >= 1
    and engine.GetLevelName():find("dm_lockdown") ~= nil or engine.GetLevelName():find("sb_field") ~= nil,
    engine.GetLevelName()
end)
T.ok("engine_playerinfo", "own player info", function()
  local ok, info = engine.GetPlayerInfo(engine.GetLocalPlayer())
  return ok and type(info.name) == "string", ok and info.name
end)
T.raises("engine_index_checked", "not a player index", function() engine.GetPlayerInfo(9999) end)
T.ok("no_commands", "no way to run console commands", function()
  return engine.ClientCmd == nil and engine.ClientCmd_Unrestricted == nil and engine.ExecuteClientCmd == nil
    and engine.ServerCmd == nil and engine.ChangeTeam == nil
end)
T.ok("no_filesystem", "no file library", function()
  return filesystem == nil and package.loaded.filesystem == nil and networkstringtable == nil
end)
T.ok("no_fatal_calls", "dbg.Error and command line access are missing", function()
  return dbg.Error == nil and dbg.SpewActivate == nil and cvar.GetCommandLineValue == nil
    and cvar.RevertFlaggedConVars == nil and KeyValues("a").SaveToFile == nil
end)
T.raises("convar_engine_readonly", "made by client scripts", function() cvar.FindVar("sensitivity"):SetValue(9) end)
T.raises("convar_engine_norevert", "made by client scripts", function() cvar.FindVar("sensitivity"):Revert() end)
T.ok("convar_flags_stripped", "no archive or userinfo values", function()
  local c = ConVar("luatest_client_archive", "1", _E.FCVAR.ARCHIVE + _E.FCVAR.USERINFO)
  return not c:IsFlagSet(_E.FCVAR.ARCHIVE) and not c:IsFlagSet(_E.FCVAR.USERINFO)
end)
T.ok("keyvalues_paths", "nothing outside resource files", function()
  local kv = KeyValues("x")
  return not kv:LoadFromFile("../gameinfo.txt") and not kv:LoadFromFile("cfg/config.cfg")
    and not kv:LoadFromFile("C:\\Windows\\win.ini")
end)
T.done("engine")
