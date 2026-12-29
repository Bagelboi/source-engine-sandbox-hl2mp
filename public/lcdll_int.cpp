//===== Copyright © 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: Interfaces between the client.dll and engine
//
//===========================================================================//

#define lcdll_int_cpp

#include "cbase.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "mathlib/lvector.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"



static int engine_Con_IsVisible (lua_State *L) {
  lua_pushboolean(L, engine->Con_IsVisible());
  return 1;
}

static int engine_GetAppID (lua_State *L) {
  lua_pushinteger(L, engine->GetAppID());
  return 1;
}

static int engine_GetDXSupportLevel (lua_State *L) {
  lua_pushinteger(L, engine->GetDXSupportLevel());
  return 1;
}

static int engine_GetEngineBuildNumber (lua_State *L) {
  lua_pushinteger(L, engine->GetEngineBuildNumber());
  return 1;
}

static int engine_GetGameDirectory (lua_State *L) {
  lua_pushstring(L, engine->GetGameDirectory());
  return 1;
}

static int engine_GetLastTimeStamp (lua_State *L) {
  lua_pushnumber(L, engine->GetLastTimeStamp());
  return 1;
}

static int engine_GetLevelName (lua_State *L) {
  lua_pushstring(L, engine->GetLevelName());
  return 1;
}

static int engine_GetLightForPoint (lua_State *L) {
  Vector v = engine->GetLightForPoint(luaL_checkvector(L, 1), luaL_checkboolean(L, 2));
  lua_pushvector(L, v);
  return 1;
}

static int engine_GetLightForPointFast (lua_State *L) {
  Vector v = engine->GetLightForPointFast(luaL_checkvector(L, 1), luaL_checkboolean(L, 2));
  lua_pushvector(L, v);
  return 1;
}

static int engine_GetLocalPlayer (lua_State *L) {
  lua_pushinteger(L, engine->GetLocalPlayer());
  return 1;
}

static int engine_GetMaxClients (lua_State *L) {
  lua_pushinteger(L, engine->GetMaxClients());
  return 1;
}

static int engine_GetPlayerForUserID (lua_State *L) {
  lua_pushinteger(L, engine->GetPlayerForUserID(luaL_checkint(L, 1)));
  return 1;
}

static int engine_GetProductVersionString (lua_State *L) {
  lua_pushstring(L, engine->GetProductVersionString());
  return 1;
}

static int engine_GetScreenAspectRatio (lua_State *L) {
  lua_pushnumber(L, engine->GetScreenAspectRatio());
  return 1;
}

static int engine_GetScreenSize (lua_State *L) {
  int width, height;
  engine->GetScreenSize(width, height);
  lua_pushinteger(L, width);
  lua_pushinteger(L, height);
  return 2;
}

static int engine_IsConnected (lua_State *L) {
  lua_pushboolean(L, engine->IsConnected());
  return 1;
}

static int engine_IsDrawingLoadingImage (lua_State *L) {
  lua_pushboolean(L, engine->IsDrawingLoadingImage());
  return 1;
}

static int engine_IsHLTV (lua_State *L) {
  lua_pushboolean(L, engine->IsHLTV());
  return 1;
}

static int engine_IsInGame (lua_State *L) {
  lua_pushboolean(L, engine->IsInGame());
  return 1;
}

static int engine_IsLevelMainMenuBackground (lua_State *L) {
  lua_pushboolean(L, engine->IsLevelMainMenuBackground());
  return 1;
}

static int engine_IsLowViolence (lua_State *L) {
  lua_pushboolean(L, engine->IsLowViolence());
  return 1;
}

static int engine_IsPaused (lua_State *L) {
  lua_pushboolean(L, engine->IsPaused());
  return 1;
}

static int engine_IsPlayingDemo (lua_State *L) {
  lua_pushboolean(L, engine->IsPlayingDemo());
  return 1;
}

static int engine_IsPlayingTimeDemo (lua_State *L) {
  lua_pushboolean(L, engine->IsPlayingTimeDemo());
  return 1;
}

static int engine_IsRecordingDemo (lua_State *L) {
  lua_pushboolean(L, engine->IsRecordingDemo());
  return 1;
}

static int engine_IsSkyboxVisibleFromPoint (lua_State *L) {
  lua_pushinteger(L, engine->IsSkyboxVisibleFromPoint(luaL_checkvector(L, 1)));
  return 1;
}

static int engine_IsTakingScreenshot (lua_State *L) {
  lua_pushboolean(L, engine->IsTakingScreenshot());
  return 1;
}

static int engine_Key_LookupBinding (lua_State *L) {
  lua_pushstring(L, engine->Key_LookupBinding(luaL_checkstring(L, 1)));
  return 1;
}

static int engine_MapHasHDRLighting (lua_State *L) {
  lua_pushboolean(L, engine->MapHasHDRLighting());
  return 1;
}

static int engine_SupportsHDR (lua_State *L) {
  lua_pushboolean(L, engine->SupportsHDR());
  return 1;
}

static int engine_Time (lua_State *L) {
  lua_pushnumber(L, engine->Time());
  return 1;
}

static int engine_GetPlayerInfo (lua_State *L) {
  int index = luaL_checkint(L, 1);
  luaL_argcheck(L, index >= 1 && index <= gpGlobals->maxClients, 1, "not a player index");
  player_info_t pinfo;
  if (!engine->GetPlayerInfo(index, &pinfo)) {
    lua_pushboolean(L, 0);
    lua_pushnil(L);
    return 2;
  }
  lua_pushboolean(L, 1);
  lua_newtable(L);
  lua_pushstring(L, pinfo.name);
  lua_setfield(L, -2, "name");
  lua_pushinteger(L, pinfo.userID);
  lua_setfield(L, -2, "userID");
  lua_pushstring(L, pinfo.guid);
  lua_setfield(L, -2, "guid");
  lua_pushboolean(L, pinfo.fakeplayer);
  lua_setfield(L, -2, "fakeplayer");
  lua_pushboolean(L, pinfo.ishltv);
  lua_setfield(L, -2, "ishltv");
  return 2;
}


// The one request a client script can make of its server: "hl2sb_menu" and
// arguments of letters, digits, '_', '.' and '-' only. The command name is fixed
// here and nothing that could end it or start another one gets through.
#define SANDBOX_REQUEST_COMMAND "hl2sb_menu"
#define SANDBOX_MAX_ARGS 8
#define SANDBOX_MAX_ARG 32
#define SANDBOX_MAX_REQUEST 200

static int engine_RequestSandbox (lua_State *L) {
  int n = lua_gettop(L);
  luaL_argcheck(L, n >= 1 && n <= SANDBOX_MAX_ARGS, 1, "1 to 8 arguments expected");
  char command[ SANDBOX_MAX_REQUEST ] = SANDBOX_REQUEST_COMMAND;
  size_t used = Q_strlen(command);
  for (int i = 1; i <= n; i++) {
    size_t length;
    const char *arg = luaL_checklstring(L, i, &length);
    luaL_argcheck(L, length > 0 && length <= SANDBOX_MAX_ARG, i, "argument is empty or too long");
    for (size_t j = 0; j < length; j++) {
      char c = arg[j];
      luaL_argcheck(L, (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') ||
                       c == '_' || c == '.' || c == '-', i, "only letters, digits, '_', '.' and '-' are allowed");
    }
    luaL_argcheck(L, used + length + 2 <= sizeof( command ), i, "the request is too long");
    command[ used++ ] = ' ';
    memcpy(command + used, arg, length);
    used += length;
    command[ used ] = '\0';
  }
  engine->ServerCmd(command);
  return 0;
}


// ClientCmd, ServerCmd, ChangeTeam and the other calls that act for the player
// are left out: a server can supply the script that runs here.
static const luaL_Reg enginelib[] = {
  {"Con_IsVisible", engine_Con_IsVisible},
  {"GetAppID", engine_GetAppID},
  {"GetDXSupportLevel", engine_GetDXSupportLevel},
  {"GetEngineBuildNumber", engine_GetEngineBuildNumber},
  {"GetGameDirectory", engine_GetGameDirectory},
  {"GetLastTimeStamp", engine_GetLastTimeStamp},
  {"GetLevelName", engine_GetLevelName},
  {"GetLightForPoint", engine_GetLightForPoint},
  {"GetLightForPointFast", engine_GetLightForPointFast},
  {"GetLocalPlayer", engine_GetLocalPlayer},
  {"GetMaxClients", engine_GetMaxClients},
  {"GetPlayerForUserID", engine_GetPlayerForUserID},
  {"GetProductVersionString", engine_GetProductVersionString},
  {"GetScreenAspectRatio", engine_GetScreenAspectRatio},
  {"GetScreenSize", engine_GetScreenSize},
  {"IsConnected", engine_IsConnected},
  {"IsDrawingLoadingImage", engine_IsDrawingLoadingImage},
  {"IsHLTV", engine_IsHLTV},
  {"IsInGame", engine_IsInGame},
  {"IsLevelMainMenuBackground", engine_IsLevelMainMenuBackground},
  {"IsLowViolence", engine_IsLowViolence},
  {"IsPaused", engine_IsPaused},
  {"IsPlayingDemo", engine_IsPlayingDemo},
  {"IsPlayingTimeDemo", engine_IsPlayingTimeDemo},
  {"IsRecordingDemo", engine_IsRecordingDemo},
  {"IsSkyboxVisibleFromPoint", engine_IsSkyboxVisibleFromPoint},
  {"IsTakingScreenshot", engine_IsTakingScreenshot},
  {"Key_LookupBinding", engine_Key_LookupBinding},
  {"MapHasHDRLighting", engine_MapHasHDRLighting},
  {"SupportsHDR", engine_SupportsHDR},
  {"Time", engine_Time},
  {"GetPlayerInfo", engine_GetPlayerInfo},
  {"RequestSandbox", engine_RequestSandbox},
  {NULL, NULL}
};

/*
** Open engine library
*/
LUALIB_API int luaopen_engine (lua_State *L) {
  luaL_register(L, LUA_ENGINELIBNAME, enginelib);
  return 1;
}

