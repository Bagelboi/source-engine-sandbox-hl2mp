//===========================================================================//
//
// Purpose: CRecipientFilter and CPASFilter in Lua. The userdata is the filter
//          itself.
//
//===========================================================================//

#include "cbase.h"
#include "luamanager.h"
#include "luasrclib.h"
#ifdef CLIENT_DLL
#include "c_recipientfilter.h"
#include "lc_recipientfilter.h"
#define LuaRecipientFilter C_RecipientFilter
#else
#include "recipientfilter.h"
#include "lrecipientfilter.h"
#define LuaRecipientFilter CRecipientFilter
#endif
#include "lbaseplayer_shared.h"
#include "mathlib/lvector.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"


LUALIB_API lua_CRecipientFilter &luaL_checkrecipientfilter (lua_State *L, int narg) {
  void *p = lua_touserdata(L, narg);
  if (p && lua_getmetatable(L, narg)) {
    lua_getfield(L, LUA_REGISTRYINDEX, "CRecipientFilter");
    bool bPlain = lua_rawequal(L, -1, -2) != 0;
    lua_pop(L, 2);
    if (bPlain)
      return *(LuaRecipientFilter *)p;
  }
  CPASFilter *pPAS = (CPASFilter *)luaL_checkudata(L, narg, "CPASFilter");
  return *pPAS;
}

LUALIB_API lua_CPASFilter &luaL_checkpasfilter (lua_State *L, int narg) {
  return *(CPASFilter *)luaL_checkudata(L, narg, "CPASFilter");
}

LUA_API lua_CRecipientFilter &lua_torecipientfilter (lua_State *L, int idx) {
  return luaL_checkrecipientfilter(L, idx);
}

LUA_API lua_CPASFilter &lua_topasfilter (lua_State *L, int idx) {
  return luaL_checkpasfilter(L, idx);
}

static void SetFilterMetatable (lua_State *L, const char *pName) {
  luaL_getmetatable(L, pName);
  lua_setmetatable(L, -2);
}


static int CRecipientFilter_AddAllPlayers (lua_State *L) {
  luaL_checkrecipientfilter(L, 1).AddAllPlayers();
  return 0;
}

static int CRecipientFilter_AddRecipient (lua_State *L) {
  luaL_checkrecipientfilter(L, 1).AddRecipient(luaL_checkplayer(L, 2));
  return 0;
}

static int CRecipientFilter_AddRecipientsByPAS (lua_State *L) {
  luaL_checkrecipientfilter(L, 1).AddRecipientsByPAS(luaL_checkvector(L, 2));
  return 0;
}

static int CRecipientFilter_GetRecipientCount (lua_State *L) {
  lua_pushinteger(L, luaL_checkrecipientfilter(L, 1).GetRecipientCount());
  return 1;
}

static int CRecipientFilter_GetRecipientIndex (lua_State *L) {
  lua_CRecipientFilter &filter = luaL_checkrecipientfilter(L, 1);
  int slot = luaL_checkint(L, 2);
  luaL_argcheck(L, slot >= 0 && slot < filter.GetRecipientCount(), 2, "slot out of range");
  lua_pushinteger(L, filter.GetRecipientIndex(slot));
  return 1;
}

static int CRecipientFilter_IsReliable (lua_State *L) {
  lua_pushboolean(L, luaL_checkrecipientfilter(L, 1).IsReliable());
  return 1;
}

static int CRecipientFilter_MakeReliable (lua_State *L) {
  luaL_checkrecipientfilter(L, 1).MakeReliable();
  return 0;
}

static int CRecipientFilter_RemoveAllRecipients (lua_State *L) {
  luaL_checkrecipientfilter(L, 1).Reset();
  return 0;
}

static int CRecipientFilter_UsePredictionRules (lua_State *L) {
  luaL_checkrecipientfilter(L, 1).UsePredictionRules();
  return 0;
}

#ifndef CLIENT_DLL
static int CRecipientFilter_RemoveRecipient (lua_State *L) {
  luaL_checkrecipientfilter(L, 1).RemoveRecipient(luaL_checkplayer(L, 2));
  return 0;
}
#endif


static const luaL_Reg CRecipientFiltermeta[] = {
  {"AddAllPlayers", CRecipientFilter_AddAllPlayers},
  {"AddRecipient", CRecipientFilter_AddRecipient},
  {"AddRecipientsByPAS", CRecipientFilter_AddRecipientsByPAS},
  {"GetRecipientCount", CRecipientFilter_GetRecipientCount},
  {"GetRecipientIndex", CRecipientFilter_GetRecipientIndex},
  {"IsReliable", CRecipientFilter_IsReliable},
  {"MakeReliable", CRecipientFilter_MakeReliable},
  {"RemoveAllRecipients", CRecipientFilter_RemoveAllRecipients},
  {"UsePredictionRules", CRecipientFilter_UsePredictionRules},
#ifndef CLIENT_DLL
  {"RemoveRecipient", CRecipientFilter_RemoveRecipient},
#endif
  {NULL, NULL}
};


static int CRecipientFilter___gc (lua_State *L) {
  LuaRecipientFilter *pFilter = (LuaRecipientFilter *)luaL_checkudata(L, 1, "CRecipientFilter");
  // without a metatable it can neither be used nor destroyed again
  lua_pushnil(L);
  lua_setmetatable(L, 1);
  pFilter->~LuaRecipientFilter();
  return 0;
}

static int CPASFilter___gc (lua_State *L) {
  CPASFilter *pFilter = &luaL_checkpasfilter(L, 1);
  lua_pushnil(L);
  lua_setmetatable(L, 1);
  pFilter->~CPASFilter();
  return 0;
}

static int luasrc_CRecipientFilter (lua_State *L) {
  new (lua_newuserdata(L, sizeof(LuaRecipientFilter))) LuaRecipientFilter();
  SetFilterMetatable(L, "CRecipientFilter");
  return 1;
}

static int luasrc_CPASFilter (lua_State *L) {
  const Vector &origin = luaL_checkvector(L, 1);
  new (lua_newuserdata(L, sizeof(CPASFilter))) CPASFilter(origin);
  SetFilterMetatable(L, "CPASFilter");
  return 1;
}

static void RegisterFilter (lua_State *L, const char *pName, lua_CFunction gc) {
  luaL_newmetatable(L, pName);
  luaL_register(L, NULL, CRecipientFiltermeta);
  lua_pushvalue(L, -1);
  lua_setfield(L, -2, "__index");  /* metatable.__index = metatable */
  lua_pushcfunction(L, gc);
  lua_setfield(L, -2, "__gc");
  lua_pushstring(L, "recipientfilter");
  lua_setfield(L, -2, "__type");  /* metatable.__type = "recipientfilter" */
  lua_pop(L, 1);
}

/*
** Open CRecipientFilter and CPASFilter
*/
LUALIB_API int luaopen_CRecipientFilter (lua_State *L) {
  RegisterFilter(L, "CRecipientFilter", CRecipientFilter___gc);
  lua_pushcfunction(L, luasrc_CRecipientFilter);
  lua_setglobal(L, "CRecipientFilter");
  return 0;
}

LUALIB_API int luaopen_CPASFilter (lua_State *L) {
  RegisterFilter(L, "CPASFilter", CPASFilter___gc);
  lua_pushcfunction(L, luasrc_CPASFilter);
  lua_setglobal(L, "CPASFilter");
  return 0;
}
