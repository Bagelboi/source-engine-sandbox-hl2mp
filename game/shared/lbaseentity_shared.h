//========= Copyright © 1996-2005, Valve Corporation, All rights reserved. ============//
//
// Purpose: 
//
// $NoKeywords: $
//=============================================================================//

#ifndef LBASEENTITY_SHARED_H
#define LBASEENTITY_SHARED_H
#ifdef _WIN32
#pragma once
#endif

#include "lua.hpp"

/* type for CBaseEntity functions */
typedef CBaseEntity lua_CBaseEntity;



/*
** access functions (stack -> C)
*/

LUA_API lua_CBaseEntity     *(lua_toentity) (lua_State *L, int idx);


/*
** push functions (C -> stack)
*/
LUA_API void  (lua_pushentity) (lua_State *L, lua_CBaseEntity *pEntity);



LUALIB_API lua_CBaseEntity *(luaL_checkentity) (lua_State *L, int narg);
LUALIB_API lua_CBaseEntity *(luaL_optentity) (lua_State *L, int narg,
                                                            lua_CBaseEntity *def);


// an argument used to index an engine array: 0 <= argument < count
int luaL_checkrange (lua_State *L, int narg, int count);

// The values scripts keep on an entity, which for a scripted entity or weapon
// is also where its methods are, see lentity.cpp.
void lua_pushentitytable (lua_State *L, CBaseEntity *pEntity, bool bCreate);
// makes that table from <lib>.get(classname), keeping what was already in it
bool luasrc_initentitytable (lua_State *L, CBaseEntity *pEntity, const char *lib, const char *classname);
// pushes the named function from the table
bool luasrc_beginmethod (lua_State *L, CBaseEntity *pEntity, const char *name);

#ifdef CLIENT_DLL
// The local player's weapon while its script runs: the script may then predict
// with it and its owner. Returns the previous one.
C_BaseEntity *luasrc_setpredictedweapon (C_BaseEntity *pWeapon);
// keeps the functions prediction needs, before the client's metatables are cut down
void luasrc_keeppredicted (lua_State *L);
#else
// a physics object is handed to scripts as its entity, see lbaseentity.cpp
void lua_pushphysicsobject (lua_State *L, CBaseEntity *pEntity);
#endif

#endif // LBASEENTITY_SHARED_H
