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
#ifdef HL2SB
#include "lhttp.h"
#include "sb_net.h"
#ifdef CLIENT_DLL
LUALIB_API int (luaopen_cam) (lua_State *L);
LUALIB_API int (luaopen_sbaudio_client) (lua_State *L);
#else
LUALIB_API int (luaopen_sbtext) (lua_State *L);
LUALIB_API int (luaopen_sbaudio) (lua_State *L);
#endif
#endif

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
  {LUA_GAMETRACELIBNAME, luaopen_CGameTrace},
  {LUA_BASEENTITYLIBNAME, luaopen_CBaseEntity},
  {LUA_BASEENTITYLIBNAME, luaopen_CBaseEntity_shared},
  {LUA_BASEPLAYERLIBNAME, luaopen_CBasePlayer},
  {LUA_BASEPLAYERLIBNAME, luaopen_CBasePlayer_shared},
  {LUA_BASECOMBATWEAPONLIBNAME, luaopen_CBaseCombatWeapon},
  {LUA_HL2MPPLAYERLIBNAME, luaopen_CHL2MP_Player_shared},
  {LUA_RECIPIENTFILTERLIBNAME, luaopen_CRecipientFilter},
  {LUA_PASFILTERLIBNAME, luaopen_CPASFilter},
  {LUA_UTILLIBNAME, luaopen_UTIL_shared},
  {LUA_TAKEDAMAGEINFOLIBNAME, luaopen_CTakeDamageInfo},
#ifdef CLIENT_DLL
  {LUA_FONTFLAGLIBNAME, luaopen_FONTFLAG},
  {LUA_FONTLIBNAME, luaopen_HFont},
  {LUA_HSCHEMELIBNAME, luaopen_HScheme},
  {LUA_ISCHEMELIBNAME, luaopen_IScheme},
  {LUA_SCHEMELIBNAME, luaopen_scheme},
  {LUA_SURFACELIBNAME, luaopen_surface},
  {LUA_INPUTLIBNAME, luaopen_input},
  {LUA_ENGINEVGUILIBNAME, luaopen_enginevgui},
  {LUA_PANELLIBNAME, luaopen_Panel},
  {LUA_VGUILIBNAME, luaopen_EditablePanel},
  {LUA_VGUILIBNAME, luaopen_vgui_Panel},
  {LUA_VGUILIBNAME, luaopen_vgui_Frame},
  {LUA_VGUILIBNAME, luaopen_vgui_Button},
  {LUA_VGUILIBNAME, luaopen_vgui_CheckButton},
  {LUA_VGUILIBNAME, luaopen_vgui_PropertyPage},
  {LUA_VGUILIBNAME, luaopen_vgui_PropertyDialog},
#ifdef HL2SB
  {LUA_VGUILIBNAME, luaopen_vgui_TextEntry},
#endif
#endif
#ifndef CLIENT_DLL
  {LUA_HL2MPPLAYERLIBNAME, luaopen_CHL2MP_Player},
  {LUA_FILESYSTEMLIBNAME, luaopen_filesystem},
  {LUA_INETWORKSTRINGTABLELIBNAME, luaopen_INetworkStringTable},
  {LUA_NETWORKSTRINGTABLELIBNAME, luaopen_networkstringtable},
  {LUA_BASEANIMATINGLIBNAME, luaopen_CBaseAnimating},
  {LUA_ENTLISTLIBNAME, luaopen_gEntList},
  {LUA_UTILLIBNAME, luaopen_UTIL},
#endif
#ifdef HL2SB
  {"sbox", luaopen_sbox},
  {"sbface", luaopen_sbface},
  {"SBHttp", luaopen_SBHttp},
  {"sbnet", luaopen_sbnet},
#ifdef CLIENT_DLL
  {"cam", luaopen_cam},
  {"sound", luaopen_sbaudio_client},
#else
  {"sbtext", luaopen_sbtext},
  {"sbaudio", luaopen_sbaudio},
#endif
#endif
  // the metamethods of all entity classes, after the classes
  {"EntityValues", luaopen_EntityValues},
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

