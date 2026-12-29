//========== Copyleft © 2011, Team Sandbox, Some rights reserved. ===========//
//
// Purpose: 
//
// $NoKeywords: $
//===========================================================================//


#define lsrcinit_cpp

#include "cbase.h"
#include "lua.hpp"

#include "luasrclib.h"
#include "lauxlib.h"


// Client states run scripts a server can supply, see the libraries themselves
// for what is left out there. Libraries of the mod that are not listed are not
// ported.
static const luaL_Reg luasrclibs[] = {
  {LUA_COLORLIBNAME, luaopen_Color},
  {LUA_CONCOMMANDLIBNAME, luaopen_ConCommand},
  {LUA_CONTENTSLIBNAME, luaopen_CONTENTS},
  {LUA_CONVARLIBNAME, luaopen_ConVar},
  {LUA_CVARLIBNAME, luaopen_cvar},
  {LUA_DBGLIBNAME, luaopen_dbg},
  {LUA_ENGINELIBNAME, luaopen_engine},
  {LUA_FCVARLIBNAME, luaopen_FCVAR},
  {LUA_GLOBALSLIBNAME, luaopen_gpGlobals},
  {LUA_INLIBNAME, luaopen_IN},
  {LUA_KEYVALUESLIBNAME, luaopen_KeyValues},
  {LUA_MASKLIBNAME, luaopen_MASK},
  {LUA_MATHLIBLIBNAME, luaopen_mathlib},
  {LUA_MATRIXLIBNAME, luaopen_matrix3x4_t},
  {LUA_QANGLELIBNAME, luaopen_QAngle},
  {LUA_RANDOMLIBNAME, luaopen_random},
  {LUA_SURFLIBNAME, luaopen_SURF},
  {LUA_VECTORLIBNAME, luaopen_Vector},
  {LUA_VMATRIXLIBNAME, luaopen_VMatrix},
#ifndef CLIENT_DLL
  {LUA_FILESYSTEMLIBNAME, luaopen_filesystem},
  {LUA_INETWORKSTRINGTABLELIBNAME, luaopen_INetworkStringTable},
  {LUA_NETWORKSTRINGTABLELIBNAME, luaopen_networkstringtable},
#endif
  {NULL, NULL}
};


LUALIB_API void luasrc_openlibs (lua_State *L) {
  const luaL_Reg *lib = luasrclibs;
  for (; lib->func; lib++) {
    lua_pushcfunction(L, lib->func);
    lua_pushstring(L, lib->name);
    lua_call(L, 1, 0);
  }
}

