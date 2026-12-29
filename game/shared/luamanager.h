//========= Copyright © 1996-2005, Valve Corporation, All rights reserved. ============//
//
// Purpose: 
//
// $NoKeywords: $
//=============================================================================//

#ifndef LUAMANAGER_H
#define LUAMANAGER_H
#ifdef _WIN32
#pragma once
#endif

#include "lua.hpp"

#define LUA_ROOT					"lua" // Can't be "LUA_PATH" because luaconf.h uses it.
#define LUA_PATH_CACHE				"lua_cache"
#define LUA_PATH_ADDONS				"addons"
#define LUA_PATH_ENUM				LUA_ROOT "\\includes\\enum"
#define LUA_PATH_EXTENSIONS			LUA_ROOT "\\includes\\extensions"
#define LUA_PATH_MODULES			LUA_ROOT "\\includes\\modules"
#define LUA_PATH_INCLUDES			LUA_ROOT "\\includes"
#define LUA_PATH_GAME_CLIENT		LUA_ROOT "\\game\\client"
#define LUA_PATH_GAME_SERVER		LUA_ROOT "\\game\\server"
#define LUA_PATH_GAME_SHARED		LUA_ROOT "\\game\\shared"
#define LUA_PATH_EFFECTS			LUA_ROOT "\\effects"
#define LUA_PATH_ENTITIES			LUA_ROOT "\\entities"
#define LUA_PATH_GAMEUI				LUA_ROOT "\\gameui"
#define LUA_PATH_WEAPONS			LUA_ROOT "\\weapons"


#define LUA_BASE_ENTITY_CLASS		"prop_scripted"
#define LUA_BASE_ENTITY_FACTORY		"CBaseAnimating"
#define LUA_BASE_WEAPON				"weapon_hl2mpbase_scriptedweapon"
#define LUA_BASE_GAMEMODE			"deathmatch"


#define LUA_MAX_WEAPON_ACTIVITIES	32


#pragma warning( disable: 4800 )	// forcing value to bool 'true' or 'false' (performance warning)

#define BEGIN_LUA_SET_ENUM_LIB(L, libraryName) \
  const char *lib = libraryName; \
  lua_getglobal(L, "_E"); \
  lua_newtable(L);

#define lua_pushenum(L, enum, shortname) \
  lua_pushinteger(L, enum); \
  lua_setfield(L, -2, shortname);

#define END_LUA_SET_ENUM_LIB(L) \
  lua_setfield(L, -2, lib); \
  lua_pop(L, 1);

// Calls from C++ into Lua.
//
// BEGIN_LUA_CALL_*, push the arguments, END_LUA_CALL_*( nArgs, nResults ).
// All calls are protected. While luasrc_canhook() is true, exactly nResults
// values (nil for anything missing, or after an error) are on the stack after
// END, and have to be taken off again, usually by one of the RETURN_LUA_ macros.
// While it is false nothing is called or pushed, so code that reads the results
// itself has to be inside "if ( luasrc_canhook() )".

// true if Lua is up and this is the thread it runs on
bool        luasrc_canhook (void);
// false once the panel's state has been closed (L is NULL then)
bool        luasrc_canhookpanel (lua_State *L);
// pushes the method the script stored on a panel, false if there is none
bool        luasrc_beginpanelmethod (lua_State *L, int ref, const char *name);
bool        luasrc_beginhook (lua_State *L, const char *name);
void        luasrc_endcall (lua_State *L, int nargs, int nresults);
void        luasrc_pushnils (lua_State *L, int n);
// true if the userdata at idx has the metatable registered as tname. Never raises.
bool        luasrc_isudata (lua_State *L, int idx, const char *tname);
// a copy of the string at idx that stays valid after it is popped
const char *luasrc_tempstring (lua_State *L, int idx);
// true if the active gamemode has a function of this name
bool        luasrc_gamemodehas (const char *name);

#define BEGIN_LUA_CALL_HOOK(functionName) \
  if (luasrc_canhook()) { \
    if (luasrc_beginhook(L, functionName)) {

#define END_LUA_CALL_HOOK(nArgs, nresults) \
      luasrc_endcall(L, (nArgs) + 2, nresults); \
    } \
    else \
      luasrc_pushnils(L, nresults); \
  }

// the method macros need lbaseentity_shared.h
#define BEGIN_LUA_CALL_WEAPON_METHOD(functionName) \
  if (luasrc_canhook()) { \
    if (luasrc_beginmethod(L, this, functionName)) { \
      lua_pushweapon(L, this);

#define END_LUA_CALL_WEAPON_METHOD(nArgs, nresults) \
      luasrc_endcall(L, (nArgs) + 1, nresults); \
    } \
    else \
      luasrc_pushnils(L, nresults); \
  }

#define BEGIN_LUA_CALL_WEAPON_HOOK(functionName, pWeapon) \
  if (luasrc_canhook() && (pWeapon)->IsScripted()) { \
    if (luasrc_beginmethod(L, pWeapon, functionName)) { \
      lua_pushweapon(L, pWeapon);

#define END_LUA_CALL_WEAPON_HOOK(nArgs, nresults) \
      luasrc_endcall(L, (nArgs) + 1, nresults); \
    } \
    else \
      luasrc_pushnils(L, nresults); \
  }

#define BEGIN_LUA_CALL_ENTITY_METHOD(functionName) \
  if (luasrc_canhook()) { \
    if (luasrc_beginmethod(L, this, functionName)) { \
      lua_pushanimating(L, this);

#define END_LUA_CALL_ENTITY_METHOD(nArgs, nresults) \
      luasrc_endcall(L, (nArgs) + 1, nresults); \
    } \
    else \
      luasrc_pushnils(L, nresults); \
  }

#define BEGIN_LUA_CALL_TRIGGER_METHOD(functionName) \
  if (luasrc_canhook()) { \
    if (luasrc_beginmethod(L, this, functionName)) { \
      lua_pushentity(L, this);

#define END_LUA_CALL_TRIGGER_METHOD(nArgs, nresults) \
      luasrc_endcall(L, (nArgs) + 1, nresults); \
    } \
    else \
      luasrc_pushnils(L, nresults); \
  }

// panel methods, the classes are CLuaPanel (lPanel.h)
#define BEGIN_LUA_CALL_PANEL_METHOD(functionName) \
  if (luasrc_canhookpanel(m_lua_State)) { \
    if (luasrc_beginpanelmethod(m_lua_State, m_nTableReference, functionName)) { \
      lua_pushpanel(m_lua_State, this);

#define END_LUA_CALL_PANEL_METHOD(nArgs, nresults) \
      luasrc_endcall(m_lua_State, (nArgs) + 1, nresults); \
    } \
    else \
      luasrc_pushnils(m_lua_State, nresults); \
  }

// The RETURN_LUA_ macros take one result off the stack and return it from the
// calling function if it has the right type. Anything else is ignored.
#define RETURN_LUA_NONE() \
  if (luasrc_canhook()) { \
    bool bStop = lua_isboolean(L, -1) && !lua_toboolean(L, -1); \
    lua_pop(L, 1); \
    if (bStop) \
      return; \
  }

#define RETURN_LUA_PANEL_NONE() \
  if (luasrc_canhookpanel(m_lua_State)) { \
    bool bStop = lua_isboolean(m_lua_State, -1) && !lua_toboolean(m_lua_State, -1); \
    lua_pop(m_lua_State, 1); \
    if (bStop) \
      return; \
  }

#define RETURN_LUA_VALUE_IF(condition, type, value) \
  if (luasrc_canhook()) { \
    if (condition) { \
      type res = value; \
      lua_pop(L, 1); \
      return res; \
    } \
    lua_pop(L, 1); \
  }

#define RETURN_LUA_BOOLEAN() \
  RETURN_LUA_VALUE_IF(lua_isboolean(L, -1), bool, lua_toboolean(L, -1) != 0)

#define RETURN_LUA_PANEL_BOOLEAN() \
  if (luasrc_canhookpanel(m_lua_State)) { \
    if (lua_isboolean(m_lua_State, -1)) { \
      bool res = lua_toboolean(m_lua_State, -1) != 0; \
      lua_pop(m_lua_State, 1); \
      return res; \
    } \
    lua_pop(m_lua_State, 1); \
  }

#define RETURN_LUA_NUMBER() \
  RETURN_LUA_VALUE_IF(lua_isnumber(L, -1), float, lua_tonumber(L, -1))

#define RETURN_LUA_INTEGER() \
  RETURN_LUA_VALUE_IF(lua_isnumber(L, -1), int, lua_tointeger(L, -1))

#define RETURN_LUA_ACTIVITY() \
  RETURN_LUA_VALUE_IF(lua_isnumber(L, -1), Activity, (Activity)lua_tointeger(L, -1))

#define RETURN_LUA_STRING() \
  RETURN_LUA_VALUE_IF(lua_isstring(L, -1), const char *, luasrc_tempstring(L, -1))

#define RETURN_LUA_VECTOR() \
  RETURN_LUA_VALUE_IF(luasrc_isudata(L, -1, "Vector"), Vector, luaL_checkvector(L, -1))

#define RETURN_LUA_ANGLE() \
  RETURN_LUA_VALUE_IF(luasrc_isudata(L, -1, "QAngle"), QAngle, luaL_checkangle(L, -1))

// the entity macros need lbaseentity_shared.h. A NULL or removed entity is ignored.
#define RETURN_LUA_ENTITY_CLASS(CLASS) \
  if (luasrc_canhook()) { \
    CLASS *res = dynamic_cast<CLASS *>(lua_toentity(L, -1)); \
    lua_pop(L, 1); \
    if (res) \
      return res; \
  }

#define RETURN_LUA_ENTITY() RETURN_LUA_ENTITY_CLASS(CBaseEntity)
#define RETURN_LUA_WEAPON() RETURN_LUA_ENTITY_CLASS(CBaseCombatWeapon)
#define RETURN_LUA_PLAYER() RETURN_LUA_ENTITY_CLASS(CBasePlayer)

extern ConVar gamemode;

LUALIB_API int luaL_checkboolean (lua_State *L, int narg);
LUALIB_API int luaL_optboolean (lua_State *L, int narg,
                                              int def);

#ifdef CLIENT_DLL
extern lua_State *LGameUI; // gameui state
#endif

extern lua_State *L;


// Set to true between LevelInit and LevelShutdown.
extern bool	g_bLuaInitialized;

#ifdef CLIENT_DLL
void       luasrc_init_gameui (void);
void       luasrc_shutdown_gameui (void);
#endif

// Writes to lua_debug.log, unless lua_debug_log is 0.
void       luasrc_log (lua_State *L, const char *format, ...);

void       luasrc_init (void);
void       luasrc_shutdown (void);

LUA_API int   (luasrc_dostring) (lua_State *L, const char *string);
LUA_API int   (luasrc_dofile) (lua_State *L, const char *filename);
LUA_API void  (luasrc_dofolder) (lua_State *L, const char *path);

LUA_API int   (luasrc_pcall) (lua_State *L, int nargs, int nresults, int errfunc);
LUA_API void  (luasrc_print) (lua_State *L, int narg);
LUA_API void  (luasrc_dumpstack) (lua_State *L);

// void    luasrc_LoadEffects (const char *path = 0);
void       luasrc_LoadEntities (const char *path = 0);
void       luasrc_LoadWeapons (const char *path = 0);

bool       luasrc_LoadGamemode (const char *gamemode);
bool       luasrc_SetGamemode (const char *gamemode);
// runs the game scripts of this side and loads the gamemode, after luasrc_init
void       luasrc_loadgame (void);
// for dbg.Warning: a repeated message is only logged a few times
void       luasrc_logwarning (lua_State *L, const char *message);

#endif // LUAMANAGER_H
