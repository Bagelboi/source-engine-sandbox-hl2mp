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
#include <LKeyValues.h>
#include "scripted_controls/lPropertyPage.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

LPropertyPage::LPropertyPage(Panel *parent, const char *panelName, lua_State *L)
	: PropertyPage(parent, panelName), CLuaPanel(L, this)
{
}

//-----------------------------------------------------------------------------
// Purpose: Called when page is loaded.  Data should be reloaded from document into controls.
//-----------------------------------------------------------------------------
void LPropertyPage::OnResetData()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnResetData" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: Called when the OK / Apply button is pressed.  Changed data should be written into document.
//-----------------------------------------------------------------------------
void LPropertyPage::OnApplyChanges()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnApplyChanges" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: Designed to be overriden
//-----------------------------------------------------------------------------
void LPropertyPage::OnPageShow()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnPageShow" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: Designed to be overriden
//-----------------------------------------------------------------------------
void LPropertyPage::OnPageHide()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnPageHide" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: 
// Input  : *pageTab - 
//-----------------------------------------------------------------------------
void LPropertyPage::OnPageTabActivated(Panel *pageTab)
{
	_pageTab = pageTab;

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnPageTabActivated" );
		lua_pushpanel( m_lua_State, pageTab );
	END_LUA_CALL_PANEL_METHOD( 1, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LPropertyPage::OnKeyCodeTyped(KeyCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKeyCodeTyped" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnKeyCodeTyped(code);
}

LUAPANEL_GET(PropertyPage, HasUserConfigSettings, 1, lua_pushboolean(L, p->HasUserConfigSettings()))

#define M(name) {#name, PropertyPage_##name}
static const luaL_Reg PropertyPagemeta[] = {
  M(HasUserConfigSettings),
  {NULL, NULL}
};
#undef M

static int luasrc_PropertyPage (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_checkstring(L, 2);
  lua_pushpanel(L, new LPropertyPage(pParent, pName, pState));
  return 1;
}

static const luaL_Reg PropertyPage_funcs[] = {
  {"PropertyPage", luasrc_PropertyPage},
  {NULL, NULL}
};

/*
** Open PropertyPage object
*/
LUALIB_API int luaopen_vgui_PropertyPage (lua_State *L) {
  luasrc_newpanelclass(L, "PropertyPage", PropertyPagemeta, "EditablePanel");
  lua_pop(L, 1);
  luaL_register(L, "vgui", PropertyPage_funcs);
  lua_pop(L, 1);
  return 0;
}
