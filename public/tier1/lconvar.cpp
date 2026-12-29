//===== Copyright © 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: 
//
// $Workfile:     $
// $Date:         $
//
//-----------------------------------------------------------------------------
// $NoKeywords: $
//===========================================================================//

#define lconvar_cpp

#include "cbase.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "lconvar.h"
#include "lbaseplayer_shared.h"
#include "datacache/imdlcache.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

/*
** access functions (stack -> C)
*/


LUA_API lua_ConCommand *lua_toconcommand (lua_State *L, int idx) {
  return luaL_checkconcommand(L, idx);
}


LUA_API lua_ConVar *lua_toconvar (lua_State *L, int idx) {
  return luaL_checkconvar(L, idx);
}



/*
** push functions (C -> stack)
*/


LUA_API void lua_pushconcommand (lua_State *L, lua_ConCommand *pConCommand) {
  if (pConCommand == NULL)
    lua_pushnil(L);
  else {
    lua_ConCommand **ppConCommand = (lua_ConCommand **)lua_newuserdata(L, sizeof(pConCommand));
    *ppConCommand = pConCommand;
    luaL_getmetatable(L, "ConCommand");
    lua_setmetatable(L, -2);
  }
}


LUA_API void lua_pushconvar (lua_State *L, lua_ConVar *pConVar) {
  if (pConVar == NULL)
    lua_pushnil(L);
  else {
    lua_ConVar **ppConVar = (lua_ConVar **)lua_newuserdata(L, sizeof(pConVar));
    *ppConVar = pConVar;
    luaL_getmetatable(L, "ConVar");
    lua_setmetatable(L, -2);
  }
}


LUALIB_API lua_ConCommand *luaL_checkconcommand (lua_State *L, int narg) {
  lua_ConCommand **d = (lua_ConCommand **)luaL_checkudata(L, narg, "ConCommand");
  return *d;
}


LUALIB_API lua_ConVar *luaL_checkconvar (lua_State *L, int narg) {
  lua_ConVar **d = (lua_ConVar **)luaL_checkudata(L, narg, "ConVar");
  return *d;
}


static int ConCommand_CanAutoComplete (lua_State *L) {
  lua_pushboolean(L, luaL_checkconcommand(L, 1)->CanAutoComplete());
  return 1;
}

static int ConCommand_IsCommand (lua_State *L) {
  lua_pushboolean(L, luaL_checkconcommand(L, 1)->IsCommand());
  return 1;
}

static int ConCommand___tostring (lua_State *L) {
  lua_pushfstring(L, "ConCommand: \"%s\"", luaL_checkconcommand(L, 1)->GetName());
  return 1;
}


static const luaL_Reg ConCommandmeta[] = {
  {"CanAutoComplete", ConCommand_CanAutoComplete},
  {"IsCommand", ConCommand_IsCommand},
  {"__tostring", ConCommand___tostring},
  {NULL, NULL}
};


// The ConVars and ConCommands made by scripts. They stay registered until the
// DLL is unloaded, so a userdata or a cached engine pointer can never dangle.
static CUtlVector< ConCommandBase * > s_OwnCommands;

static bool IsOwn (const ConCommandBase *pCommand) {
  return s_OwnCommands.Find( const_cast<ConCommandBase *>(pCommand) ) != s_OwnCommands.InvalidIndex();
}

// A server can supply client scripts: they may not read passwords, nor change
// anything they did not create themselves.
static bool IsSecret (const ConVar *pConVar) {
#ifdef CLIENT_DLL
  return pConVar->IsFlagSet( FCVAR_PROTECTED );
#else
  return false;
#endif
}

static ConVar *luaL_checkreadableconvar (lua_State *L, int narg) {
  ConVar *pConVar = luaL_checkconvar(L, narg);
  if (IsSecret(pConVar))
    luaL_argerror(L, narg, "this ConVar is protected");
  return pConVar;
}

static ConVar *luaL_checkownconvar (lua_State *L, int narg) {
  ConVar *pConVar = luaL_checkconvar(L, narg);
#ifdef CLIENT_DLL
  if (!IsOwn(pConVar))
    luaL_argerror(L, narg, "client scripts may only change ConVars made by client scripts");
#endif
  return pConVar;
}

// names end up in the console and in config files
static const char *luaL_checkcommandname (lua_State *L, int narg) {
  const char *name = luaL_checkstring(L, narg);
  bool ok = name[0] != '\0' && Q_strlen(name) < 64;
  for (const char *p = name; ok && *p; p++)
    ok = V_isalnum(*p) || *p == '_' || *p == '+' || *p == '-' || *p == '.';
  luaL_argcheck(L, ok, narg, "invalid name");
  return name;
}

#ifdef CLIENT_DLL
// commands made by the main menu scripts, dispatched in their state
static CUtlVector< ConCommandBase * > s_GameUICommands;
#endif

void CC_ConCommand( const CCommand& args )
{
	lua_State *pState = L;
#ifdef CLIENT_DLL
	if ( s_GameUICommands.Find( cvar->FindCommandBase( args[0] ) ) != s_GameUICommands.InvalidIndex() )
		pState = LGameUI;
#endif
	// the command outlives the Lua state that made it
	if ( !pState )
		return;

	MDLCACHE_CRITICAL_SECTION();

#ifdef CLIENT_DLL
	CBasePlayer *pPlayer = C_BasePlayer::GetLocalPlayer();
#else
	CBasePlayer *pPlayer = UTIL_GetCommandClient();
#endif

	lua_getglobal( pState, "concommand" );
	if ( lua_istable( pState, -1 ) )
	{
		lua_getfield( pState, -1, "Dispatch" );
		if ( lua_isfunction( pState, -1 ) )
		{
			lua_remove( pState, -2 );
			// the main menu state has no player type
			if ( pState == L )
				lua_pushplayer( pState, pPlayer );
			else
				lua_pushnil( pState );
			lua_pushstring( pState, args[0] );
			lua_pushstring( pState, args.ArgS() );
			luasrc_pcall( pState, 3, 0, 0 );
		}
		else
			lua_pop( pState, 2 );
	}
	else
		lua_pop( pState, 1 );
}

static int luasrc_ConCommand (lua_State *L) {
  const char *pName = luaL_checkcommandname(L, 1);
  const char *pHelp = luaL_optstring(L, 2, "");

  if (cvar->FindCommandBase(pName)) {
    lua_pushconcommand(L, cvar->FindCommand(pName));
    return 1;
  }

#ifdef CLIENT_DLL
  int flags = FCVAR_CLIENTDLL | FCVAR_CLIENTCMD_CAN_EXECUTE | FCVAR_SERVER_CAN_EXECUTE;
#else
  int flags = FCVAR_GAMEDLL | FCVAR_CLIENTCMD_CAN_EXECUTE;
#endif
  ConCommand *pConCommand = new ConCommand(strdup(pName), CC_ConCommand, strdup(pHelp), flags, NULL);
  s_OwnCommands.AddToTail( pConCommand );
#ifdef CLIENT_DLL
  if (LGameUI && lua_topointer(L, LUA_REGISTRYINDEX) == lua_topointer(LGameUI, LUA_REGISTRYINDEX))
    s_GameUICommands.AddToTail( pConCommand );
#endif
  lua_pushconcommand(L, pConCommand);
  return 1;
}

static const luaL_Reg ConCommand_funcs[] = {
  {"ConCommand", luasrc_ConCommand},
  {NULL, NULL}
};


/*
** Open ConCommand object
*/
LUALIB_API int luaopen_ConCommand (lua_State *L) {
  luaL_newmetatable(L, LUA_CONCOMMANDLIBNAME);
  luaL_register(L, NULL, ConCommandmeta);
  lua_pushvalue(L, -1);  /* push metatable */
  lua_setfield(L, -2, "__index");  /* metatable.__index = metatable */
  lua_pushstring(L, "concommand");
  lua_setfield(L, -2, "__type");  /* metatable.__type = "concommand" */
  luaL_register(L, "_G", ConCommand_funcs);
  lua_pop(L, 1);
  return 1;
}


static int ConVar_AddFlags (lua_State *L) {
  ConVar *pConVar = luaL_checkownconvar(L, 1);
#ifndef CLIENT_DLL
  pConVar->AddFlags(luaL_checkint(L, 2));
#else
  (void)pConVar;
#endif
  return 0;
}

static int ConVar_GetBool (lua_State *L) {
  lua_pushboolean(L, luaL_checkreadableconvar(L, 1)->GetBool());
  return 1;
}

static int ConVar_GetDefault (lua_State *L) {
  lua_pushstring(L, luaL_checkreadableconvar(L, 1)->GetDefault());
  return 1;
}

static int ConVar_GetFloat (lua_State *L) {
  lua_pushnumber(L, luaL_checkreadableconvar(L, 1)->GetFloat());
  return 1;
}

static int ConVar_GetHelpText (lua_State *L) {
  lua_pushstring(L, luaL_checkconvar(L, 1)->GetHelpText());
  return 1;
}

static int ConVar_GetInt (lua_State *L) {
  lua_pushinteger(L, luaL_checkreadableconvar(L, 1)->GetInt());
  return 1;
}

static int ConVar_GetMax (lua_State *L) {
  float maxVal;
  lua_pushboolean(L, luaL_checkconvar(L, 1)->GetMax(maxVal));
  lua_pushnumber(L, maxVal);
  return 2;
}

static int ConVar_GetMin (lua_State *L) {
  float minVal;
  lua_pushboolean(L, luaL_checkconvar(L, 1)->GetMin(minVal));
  lua_pushnumber(L, minVal);
  return 2;
}

static int ConVar_GetName (lua_State *L) {
  lua_pushstring(L, luaL_checkconvar(L, 1)->GetName());
  return 1;
}

static int ConVar_GetString (lua_State *L) {
  lua_pushstring(L, luaL_checkreadableconvar(L, 1)->GetString());
  return 1;
}

static int ConVar_IsCommand (lua_State *L) {
  lua_pushboolean(L, luaL_checkconvar(L, 1)->IsCommand());
  return 1;
}

static int ConVar_IsFlagSet (lua_State *L) {
  lua_pushboolean(L, luaL_checkconvar(L, 1)->IsFlagSet(luaL_checkint(L, 2)));
  return 1;
}

static int ConVar_IsRegistered (lua_State *L) {
  lua_pushboolean(L, luaL_checkconvar(L, 1)->IsRegistered());
  return 1;
}

static int ConVar_Revert (lua_State *L) {
  ConVar *pConVar = luaL_checkownconvar(L, 1);
  if (!V_strnicmp(pConVar->GetName(), "sb_http", 7))
    return luaL_error(L, "scripts cannot change %s", pConVar->GetName());
  pConVar->Revert();
  return 0;
}

static int ConVar_SetValue (lua_State *L) {
  ConVar *pConVar = luaL_checkownconvar(L, 1);
  // only the person at the computer says what scripts may reach
  if (!V_strnicmp(pConVar->GetName(), "sb_http", 7))
    return luaL_error(L, "scripts cannot change %s", pConVar->GetName());
  if (lua_type(L, 2) == LUA_TNUMBER)
    pConVar->SetValue((float)lua_tonumber(L, 2));
  else
    pConVar->SetValue(luaL_checkstring(L, 2));
  return 0;
}

static int ConVar___tostring (lua_State *L) {
  lua_pushfstring(L, "ConVar: \"%s\" = \"%s\"", luaL_checkconvar(L, 1)->GetName(), luaL_checkreadableconvar(L, 1)->GetString());
  return 1;
}


static const luaL_Reg ConVarmeta[] = {
  {"AddFlags", ConVar_AddFlags},
  {"GetBool", ConVar_GetBool},
  {"GetDefault", ConVar_GetDefault},
  {"GetFloat", ConVar_GetFloat},
  {"GetHelpText", ConVar_GetHelpText},
  {"GetInt", ConVar_GetInt},
  {"GetMax", ConVar_GetMax},
  {"GetMin", ConVar_GetMin},
  {"GetName", ConVar_GetName},
  {"GetString", ConVar_GetString},
  {"IsCommand", ConVar_IsCommand},
  {"IsFlagSet", ConVar_IsFlagSet},
  {"IsRegistered", ConVar_IsRegistered},
  {"Revert", ConVar_Revert},
  {"SetValue", ConVar_SetValue},
  {"__tostring", ConVar___tostring},
  {NULL, NULL}
};


static int luasrc_ConVar (lua_State *L) {
  const char *pName = luaL_checkcommandname(L, 1);
  if (cvar->FindCommandBase(pName)) {
    lua_pushconvar(L, cvar->FindVar(pName));
    return 1;
  }

  const char *pDefault = luaL_checkstring(L, 2);
  int flags = luaL_optint(L, 3, 0);
  const char *pHelp = luaL_optstring(L, 4, "");
  bool bMin = luaL_optboolean(L, 5, 0) != 0;
  float fMin = luaL_optnumber(L, 6, 0.0);
  bool bMax = luaL_optboolean(L, 7, 0) != 0;
  float fMax = luaL_optnumber(L, 8, 0.0);
#ifdef CLIENT_DLL
  // no archived values (they are written into config.cfg), nothing sent to the server
  flags &= FCVAR_HIDDEN | FCVAR_DONTRECORD | FCVAR_CHEAT;
  flags |= FCVAR_CLIENTDLL;
#endif

  // the ConVar keeps these pointers, so they have to be copies
  ConVar *pConVar = new ConVar(strdup(pName), strdup(pDefault), flags, strdup(pHelp), bMin, fMin, bMax, fMax);
  s_OwnCommands.AddToTail( pConVar );
  lua_pushconvar(L, pConVar);
  return 1;
}


static const luaL_Reg ConVar_funcs[] = {
  {"ConVar", luasrc_ConVar},
  {NULL, NULL}
};


/*
** Open ConVar object
*/
LUALIB_API int luaopen_ConVar (lua_State *L) {
  luaL_newmetatable(L, LUA_CONVARLIBNAME);
  luaL_register(L, NULL, ConVarmeta);
  lua_pushvalue(L, -1);  /* push metatable */
  lua_setfield(L, -2, "__index");  /* metatable.__index = metatable */
  lua_pushstring(L, "convar");
  lua_setfield(L, -2, "__type");  /* metatable.__type = "convar" */
  luaL_register(L, "_G", ConVar_funcs);
  lua_pop(L, 1);
  return 1;
}

