//===========================================================================//
//
// Purpose: Entities in Lua.
//
//          Every entity value is a userdata holding a CBaseHandle, never a
//          pointer, so a script that keeps one after the entity is gone gets an
//          error (or false from IsValid) instead of freed memory. There is one
//          metatable per class; which one a value gets, and where a method or a
//          field is looked up, follows from what the entity actually is.
//
//          Values a script stores on an entity are kept in the Lua state, keyed
//          by handle, so the engine classes stay as they are.
//
//===========================================================================//

#include "cbase.h"
#ifdef CLIENT_DLL
#include "c_hl2mp_player.h"
#else
#include "hl2mp_player.h"
#endif
#include "basecombatweapon_shared.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "lbaseentity_shared.h"
#include "lbaseplayer_shared.h"
#include "lbasecombatweapon_shared.h"
#include "hl2mp/lhl2mp_player_shared.h"
#ifdef CLIENT_DLL
#include "lc_baseanimating.h"
#else
#include "lbaseanimating.h"
#endif

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

// the leading underscore keeps it out of the client's copy of the registry
#define ENTITY_TABLES "_HL2SB_ENTITYTABLES"

static const char *s_EntityMetatables[] = {
  "CBaseEntity", "CBaseAnimating", "CBasePlayer", "CHL2MP_Player", "CBaseCombatWeapon"
};

// NULL unless the value at idx is an entity value of one of our classes
static CBaseHandle *lua_toentityhandle (lua_State *L, int idx) {
  if (lua_type(L, idx) != LUA_TUSERDATA)
    return NULL;
  CBaseHandle *hEntity = (CBaseHandle *)lua_touserdata(L, idx);
  if (!lua_getmetatable(L, idx))
    return NULL;
  for (int i = 0; i < (int)ARRAYSIZE( s_EntityMetatables ); i++) {
    lua_getfield(L, LUA_REGISTRYINDEX, s_EntityMetatables[i]);
    bool bSame = lua_rawequal(L, -1, -2) != 0;
    lua_pop(L, 1);
    if (bSame) {
      lua_pop(L, 1);
      return hEntity;
    }
  }
  lua_pop(L, 1);
  return NULL;
}

LUA_API lua_CBaseEntity *lua_toentity (lua_State *L, int idx) {
  CBaseHandle *hEntity = lua_toentityhandle(L, idx);
  if (hEntity == NULL)
    return NULL;
  return dynamic_cast<CBaseEntity *>(hEntity->Get());
}

LUA_API void lua_pushentity (lua_State *L, CBaseEntity *pEntity) {
  CBaseHandle *hEntity = new (lua_newuserdata(L, sizeof(CBaseHandle))) CBaseHandle();
  hEntity->Set(pEntity);
  const char *pMetatable = "CBaseEntity";
  if (pEntity) {
    if (dynamic_cast<CHL2MP_Player *>(pEntity))
      pMetatable = "CHL2MP_Player";
    else if (dynamic_cast<CBasePlayer *>(pEntity))
      pMetatable = "CBasePlayer";
    else if (dynamic_cast<CBaseCombatWeapon *>(pEntity))
      pMetatable = "CBaseCombatWeapon";
    else if (dynamic_cast<CBaseAnimating *>(pEntity))
      pMetatable = "CBaseAnimating";
  }
  luaL_getmetatable(L, pMetatable);
  lua_setmetatable(L, -2);
}

LUALIB_API lua_CBaseEntity *luaL_checkentity (lua_State *L, int narg) {
  CBaseEntity *pEntity = lua_toentity(L, narg);
  if (pEntity == NULL)
    luaL_argerror(L, narg, lua_toentityhandle(L, narg) ? "CBaseEntity expected, got NULL entity" : "CBaseEntity expected");
  return pEntity;
}

LUALIB_API lua_CBaseEntity *luaL_optentity (lua_State *L, int narg, CBaseEntity *def) {
  return luaL_opt(L, luaL_checkentity, narg, def);
}

// the typed accessors: push is the same for all, to/check verify the class
#define LUA_ENTITY_CLASS( CLASS, SHORT ) \
  LUA_API CLASS *lua_to##SHORT (lua_State *L, int idx) { \
    return dynamic_cast<CLASS *>(lua_toentity(L, idx)); \
  } \
  LUA_API void lua_push##SHORT (lua_State *L, CLASS *pEntity) { \
    lua_pushentity(L, pEntity); \
  } \
  LUALIB_API CLASS *luaL_check##SHORT (lua_State *L, int narg) { \
    CLASS *pEntity = dynamic_cast<CLASS *>(luaL_checkentity(L, narg)); \
    if (pEntity == NULL) \
      luaL_argerror(L, narg, #CLASS " expected"); \
    return pEntity; \
  }

LUA_ENTITY_CLASS( CBaseAnimating, animating )
LUA_ENTITY_CLASS( CBasePlayer, player )
LUA_ENTITY_CLASS( CHL2MP_Player, hl2mpplayer )
LUA_ENTITY_CLASS( CBaseCombatWeapon, weapon )

LUALIB_API lua_CBasePlayer *luaL_optplayer (lua_State *L, int narg, CBasePlayer *def) {
  return luaL_opt(L, luaL_checkplayer, narg, def);
}

LUALIB_API lua_CHL2MP_Player *luaL_opthl2mpplayer (lua_State *L, int narg, CHL2MP_Player *def) {
  return luaL_opt(L, luaL_checkhl2mpplayer, narg, def);
}

// Pushes the table of values scripts keep on the entity, or nil.
void lua_pushentitytable (lua_State *L, CBaseEntity *pEntity, bool bCreate) {
  lua_Integer key = pEntity->GetRefEHandle().ToInt();
  lua_getfield(L, LUA_REGISTRYINDEX, ENTITY_TABLES);
  lua_pushinteger(L, key);
  lua_rawget(L, -2);
  if (lua_isnil(L, -1) && bCreate) {
    lua_pop(L, 1);
    lua_newtable(L);
    lua_pushinteger(L, key);
    lua_pushvalue(L, -2);
    lua_rawset(L, -4);
  }
  lua_remove(L, -2);
}

static bool IsUsable (CBaseEntity *pEntity) {
  if (pEntity == NULL)
    return false;
#ifdef CLIENT_DLL
  return true;
#else
  return !pEntity->IsMarkedForDeletion();
#endif
}

static int luasrc_IsValid (lua_State *L) {
  lua_pushboolean(L, IsUsable(lua_toentity(L, 1)));
  return 1;
}

#define ENTITY_FIELD( name, push ) \
  if (Q_strcmp(field, name) == 0) { push; return true; }

// engine values that scripts read and write as if they were fields
static bool PushEngineField (lua_State *L, CBaseEntity *pEntity, const char *field) {
  ENTITY_FIELD( "m_iHealth", lua_pushinteger(L, pEntity->GetHealth()) )
  ENTITY_FIELD( "m_iClassname", lua_pushstring(L, pEntity->GetClassname()) )
  ENTITY_FIELD( "m_nModelIndex", lua_pushinteger(L, pEntity->GetModelIndex()) )

  if (CBasePlayer *pPlayer = dynamic_cast<CBasePlayer *>(pEntity)) {
    ENTITY_FIELD( "m_nButtons", lua_pushinteger(L, pPlayer->m_nButtons) )
    ENTITY_FIELD( "m_afButtonLast", lua_pushinteger(L, pPlayer->m_afButtonLast) )
    ENTITY_FIELD( "m_afButtonPressed", lua_pushinteger(L, pPlayer->m_afButtonPressed) )
    ENTITY_FIELD( "m_afButtonReleased", lua_pushinteger(L, pPlayer->m_afButtonReleased) )
    ENTITY_FIELD( "m_flNextAttack", lua_pushnumber(L, pPlayer->GetNextAttack()) )
  }
  if (CBaseCombatWeapon *pWeapon = dynamic_cast<CBaseCombatWeapon *>(pEntity)) {
    ENTITY_FIELD( "m_iClip1", lua_pushinteger(L, pWeapon->m_iClip1) )
    ENTITY_FIELD( "m_iClip2", lua_pushinteger(L, pWeapon->m_iClip2) )
    ENTITY_FIELD( "m_iPrimaryAmmoType", lua_pushinteger(L, pWeapon->m_iPrimaryAmmoType) )
    ENTITY_FIELD( "m_iSecondaryAmmoType", lua_pushinteger(L, pWeapon->m_iSecondaryAmmoType) )
    ENTITY_FIELD( "m_flNextPrimaryAttack", lua_pushnumber(L, pWeapon->m_flNextPrimaryAttack) )
    ENTITY_FIELD( "m_flNextSecondaryAttack", lua_pushnumber(L, pWeapon->m_flNextSecondaryAttack) )
    ENTITY_FIELD( "m_flTimeWeaponIdle", lua_pushnumber(L, pWeapon->m_flTimeWeaponIdle) )
  }
  return false;
}

#ifndef CLIENT_DLL
static bool SetEngineField (lua_State *L, CBaseEntity *pEntity, const char *field) {
  ENTITY_FIELD( "m_iHealth", pEntity->SetHealth(luaL_checkint(L, 3)) )

  if (CBasePlayer *pPlayer = dynamic_cast<CBasePlayer *>(pEntity)) {
    ENTITY_FIELD( "m_nButtons", pPlayer->m_nButtons = luaL_checkint(L, 3) )
    ENTITY_FIELD( "m_flNextAttack", pPlayer->SetNextAttack(luaL_checknumber(L, 3)) )
  }
  if (CBaseCombatWeapon *pWeapon = dynamic_cast<CBaseCombatWeapon *>(pEntity)) {
    ENTITY_FIELD( "m_iClip1", pWeapon->m_iClip1 = luaL_checkint(L, 3) )
    ENTITY_FIELD( "m_iClip2", pWeapon->m_iClip2 = luaL_checkint(L, 3) )
    ENTITY_FIELD( "m_flNextPrimaryAttack", pWeapon->m_flNextPrimaryAttack = luaL_checknumber(L, 3) )
    ENTITY_FIELD( "m_flNextSecondaryAttack", pWeapon->m_flNextSecondaryAttack = luaL_checknumber(L, 3) )
    ENTITY_FIELD( "m_flTimeWeaponIdle", pWeapon->m_flTimeWeaponIdle = luaL_checknumber(L, 3) )
  }
  return false;
}
#endif

// pushes the method from the named class's metatable, if it has one
static bool PushMethod (lua_State *L, const char *pMetatable) {
  lua_getfield(L, LUA_REGISTRYINDEX, pMetatable);
  if (!lua_istable(L, -1)) {
    lua_pop(L, 1);
    return false;
  }
  lua_pushvalue(L, 2);
  lua_rawget(L, -2);
  lua_remove(L, -2);
  if (lua_isnil(L, -1)) {
    lua_pop(L, 1);
    return false;
  }
  return true;
}

static int Entity___index (lua_State *L) {
  CBaseEntity *pEntity = lua_toentity(L, 1);
  const char *field = lua_type(L, 2) == LUA_TSTRING ? lua_tostring(L, 2) : NULL;
  if (pEntity == NULL) {
    // the one thing that can be asked of an entity that is gone
    if (field && Q_strcmp(field, "IsValid") == 0) {
      lua_pushcfunction(L, luasrc_IsValid);
      return 1;
    }
    return luaL_error(L, "attempt to index a NULL entity");
  }

  if (field && PushEngineField(L, pEntity, field))
    return 1;

  lua_pushentitytable(L, pEntity, false);
  if (lua_istable(L, -1)) {
    lua_pushvalue(L, 2);
    lua_rawget(L, -2);
    if (!lua_isnil(L, -1))
      return 1;
    lua_pop(L, 1);
  }
  lua_pop(L, 1);

  if (dynamic_cast<CHL2MP_Player *>(pEntity) && PushMethod(L, "CHL2MP_Player"))
    return 1;
  if (dynamic_cast<CBasePlayer *>(pEntity) && PushMethod(L, "CBasePlayer"))
    return 1;
  if (dynamic_cast<CBaseCombatWeapon *>(pEntity) && PushMethod(L, "CBaseCombatWeapon"))
    return 1;
  if (dynamic_cast<CBaseAnimating *>(pEntity) && PushMethod(L, "CBaseAnimating"))
    return 1;
  if (PushMethod(L, "CBaseEntity"))
    return 1;
  lua_pushnil(L);
  return 1;
}

static int Entity___newindex (lua_State *L) {
  CBaseEntity *pEntity = lua_toentity(L, 1);
  if (pEntity == NULL)
    return luaL_error(L, "attempt to index a NULL entity");
#ifndef CLIENT_DLL
  if (lua_type(L, 2) == LUA_TSTRING && SetEngineField(L, pEntity, lua_tostring(L, 2)))
    return 0;
#endif
  lua_pushentitytable(L, pEntity, true);
  lua_pushvalue(L, 2);
  lua_pushvalue(L, 3);
  lua_rawset(L, -3);
  return 0;
}

static int Entity___eq (lua_State *L) {
  lua_pushboolean(L, lua_toentity(L, 1) == lua_toentity(L, 2));
  return 1;
}

static int Entity___tostring (lua_State *L) {
  CBaseEntity *pEntity = lua_toentity(L, 1);
  if (pEntity == NULL)
    lua_pushstring(L, "NULL");
  else
    lua_pushfstring(L, "CBaseEntity: %d %s", pEntity->entindex(), pEntity->GetClassname());
  return 1;
}

static int Entity_GetRefTable (lua_State *L) {
  lua_pushentitytable(L, luaL_checkentity(L, 1), true);
  return 1;
}

static const luaL_Reg Entity_methods[] = {
  {"IsValid", luasrc_IsValid},
  {"GetRefTable", Entity_GetRefTable},
  {NULL, NULL}
};

/*
** Sets the metamethods of all entity classes, so it has to be opened after them
*/
LUALIB_API int luaopen_EntityValues (lua_State *L) {
  lua_newtable(L);
  lua_setfield(L, LUA_REGISTRYINDEX, ENTITY_TABLES);

  // one closure for all: Lua only calls __eq if both sides have the same one
  lua_pushcfunction(L, Entity___eq);
  int eq = lua_gettop(L);

  for (int i = 0; i < (int)ARRAYSIZE( s_EntityMetatables ); i++) {
    luaL_newmetatable(L, s_EntityMetatables[i]);
    lua_pushcfunction(L, Entity___index);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, Entity___newindex);
    lua_setfield(L, -2, "__newindex");
    lua_pushvalue(L, eq);
    lua_setfield(L, -2, "__eq");
    lua_pushcfunction(L, Entity___tostring);
    lua_setfield(L, -2, "__tostring");
    lua_pushstring(L, "entity");
    lua_setfield(L, -2, "__type");  /* metatable.__type = "entity" */
    lua_pop(L, 1);
  }

  luaL_getmetatable(L, "CBaseEntity");
  luaL_register(L, NULL, Entity_methods);
  lua_pop(L, 2);

  lua_pushcfunction(L, luasrc_IsValid);
  lua_setglobal(L, "IsValid");
  lua_pushentity(L, NULL);
  lua_setglobal(L, "NULL");  /* set global NULL */
  return 0;
}

// an argument used to index an engine array
int luaL_checkrange (lua_State *L, int narg, int count) {
  int i = luaL_checkint(L, narg);
  luaL_argcheck(L, i >= 0 && i < count, narg, "index out of range");
  return i;
}
