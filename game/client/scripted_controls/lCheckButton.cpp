//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: a panel class scripts can create and its Lua bindings
//
//===========================================================================//

#include "cbase.h"
#include "vgui_int.h"
#include "luamanager.h"
#include "luasrclib.h"
#include <vgui_controls/lPanel.h>
#include "lColor.h"
#include "scripted_controls/lCheckButton.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

LCheckButton::LCheckButton(Panel *parent, const char *panelName, const char *text, lua_State *L)
	: CheckButton(parent, panelName, text), CLuaPanel(L, this)
{
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LCheckButton::OnCheckButtonChecked()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnCheckButtonChecked" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

LUAPANEL_GET(CheckButton, GetDisabledBgColor, 1, lua_pushcolor(L, p->GetDisabledBgColor()))
LUAPANEL_GET(CheckButton, GetDisabledFgColor, 1, lua_pushcolor(L, p->GetDisabledFgColor()))
LUAPANEL_SET(CheckButton, SetCheckButtonCheckable, p->SetCheckButtonCheckable(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(CheckButton, SetSelected, p->SetSelected(luaL_checkboolean(L, 2) != 0))

#define M(name) {#name, CheckButton_##name}
static const luaL_Reg CheckButtonmeta[] = {
  M(GetDisabledBgColor), M(GetDisabledFgColor), M(SetCheckButtonCheckable), M(SetSelected),
  {NULL, NULL}
};
#undef M

static int luasrc_CheckButton (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_optstring(L, 2, NULL);
  const char *pText = luaL_optstring(L, 3, "");
  lua_pushpanel(L, new LCheckButton(pParent, pName, pText, pState));
  return 1;
}

static const luaL_Reg CheckButton_funcs[] = {
  {"CheckButton", luasrc_CheckButton},
  {NULL, NULL}
};

/*
** Open CheckButton object
*/
LUALIB_API int luaopen_vgui_CheckButton (lua_State *L) {
  luasrc_newpanelclass(L, "CheckButton", CheckButtonmeta, "Button");
  lua_pop(L, 1);
  luaL_register(L, "vgui", CheckButton_funcs);
  lua_pop(L, 1);
  return 0;
}
