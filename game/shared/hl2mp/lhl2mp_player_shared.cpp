//========= Copyright © 1996-2005, Valve Corporation, All rights reserved. ============//
//
// Purpose: 
//
// $NoKeywords: $
//
//=============================================================================//
#define lhl2mp_player_shared_cpp

#include "cbase.h"

#ifdef CLIENT_DLL
#include "c_hl2mp_player.h"
#else
#include "hl2mp_player.h"
#endif
#include "hl2mp_player_shared.h"

#include "luamanager.h"
#include "lhl2mp_player_shared.h"
#include "lbaseentity_shared.h"
#ifdef CLIENT_DLL
#include "lc_baseanimating.h"
#else
#include "lbaseanimating.h"
#endif
#include "mathlib/lvector.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

/*
** access functions (stack -> C)
*/


/*
** push functions (C -> stack)
*/


static int CHL2MP_Player_BecomeRagdollOnClient (lua_State *L) {
#ifdef CLIENT_DLL
  lua_pushanimating(L, luaL_checkhl2mpplayer(L, 1)->BecomeRagdollOnClient());
#else
  lua_pushboolean(L, luaL_checkhl2mpplayer(L, 1)->BecomeRagdollOnClient(luaL_checkvector(L, 2)));
#endif
  return 1;
}

static int CHL2MP_Player_CalculateIKLocks (lua_State *L) {
  luaL_checkhl2mpplayer(L, 1)->CalculateIKLocks(luaL_checknumber(L, 2));
  return 0;
}

static int CHL2MP_Player_CalcView (lua_State *L) {
  Vector eyeOrigin;
  QAngle eyeAngles;
  float zNear, zFar, fov;
  luaL_checkhl2mpplayer(L, 1)->CalcView(eyeOrigin, eyeAngles, zNear, zFar, fov);
  lua_pushvector(L, eyeOrigin);
  lua_pushangle(L, eyeAngles);
  lua_pushnumber(L, zNear);
  lua_pushnumber(L, zFar);
  lua_pushnumber(L, fov);
  return 5;
}

static int CHL2MP_Player_CanSprint (lua_State *L) {
  lua_pushboolean(L, luaL_checkhl2mpplayer(L, 1)->CanSprint());
  return 1;
}

// The mod's scripts name the animation events of later player code. Here the
// player only has SetAnimation.
static int CHL2MP_Player_DoAnimationEvent (lua_State *L) {
  CHL2MP_Player *pPlayer = luaL_checkhl2mpplayer(L, 1);
  switch (luaL_checkint(L, 2)) {
    case 0:	// PLAYERANIMEVENT_ATTACK_PRIMARY
    case 1:	// PLAYERANIMEVENT_ATTACK_SECONDARY
      pPlayer->SetAnimation(PLAYER_ATTACK1);
      break;
    case 3:	// PLAYERANIMEVENT_RELOAD
      pPlayer->SetAnimation(PLAYER_RELOAD);
      break;
  }
  return 0;
}

static const luaL_Reg CHL2MP_Playermeta[] = {
  {"DoAnimationEvent", CHL2MP_Player_DoAnimationEvent},
  {"BecomeRagdollOnClient", CHL2MP_Player_BecomeRagdollOnClient},
  {"CalculateIKLocks", CHL2MP_Player_CalculateIKLocks},
  {"CalcView", CHL2MP_Player_CalcView},
  {"CanSprint", CHL2MP_Player_CanSprint},
  {NULL, NULL}
};


static int luasrc_ToHL2MPPlayer (lua_State *L) {
  lua_pushhl2mpplayer(L, ToHL2MPPlayer(lua_toentity(L, 1)));
  return 1;
}


static const luaL_Reg CHL2MP_Player_funcs[] = {
  {"ToHL2MPPlayer", luasrc_ToHL2MPPlayer},
  {NULL, NULL}
};


/*
** Open CHL2MP_Player object
*/
LUALIB_API int luaopen_CHL2MP_Player_shared (lua_State *L) {
  luaL_newmetatable(L, "CHL2MP_Player");
  luaL_register(L, NULL, CHL2MP_Playermeta);
  lua_pushstring(L, "entity");
  lua_setfield(L, -2, "__type");  /* metatable.__type = "entity" */
  luaL_register(L, "_G", CHL2MP_Player_funcs);
  lua_pop(L, 1);
  return 1;
}

