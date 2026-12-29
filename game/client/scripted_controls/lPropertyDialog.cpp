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
#include <vgui_controls/PropertySheet.h>
#include <vgui_controls/PropertyPage.h>
#include <vgui_controls/Button.h>
#include <LKeyValues.h>
#include "scripted_controls/lPropertyDialog.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

LPropertyDialog::LPropertyDialog(Panel *parent, const char *panelName, lua_State *L)
	: PropertyDialog(parent, panelName), CLuaPanel(L, this)
{
}

//-----------------------------------------------------------------------------
// Purpose: Sets up the sheet
//-----------------------------------------------------------------------------
void LPropertyDialog::PerformLayout()
{
	BaseClass::PerformLayout();

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "PerformLayout" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: Handles command text from the buttons
//-----------------------------------------------------------------------------
void LPropertyDialog::OnCommand(const char *command)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnCommand" );
		lua_pushstring( m_lua_State, command );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnCommand(command);
}

//-----------------------------------------------------------------------------
// Purpose: called when the Cancel button is pressed
//-----------------------------------------------------------------------------
void LPropertyDialog::OnCancel()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnCancel" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}


//-----------------------------------------------------------------------------
// Purpose: 
// Input  : code - 
//-----------------------------------------------------------------------------
void LPropertyDialog::OnKeyCodeTyped(KeyCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKeyCodeTyped" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnKeyCodeTyped(code);
}


//-----------------------------------------------------------------------------
// Purpose: Command handler
//-----------------------------------------------------------------------------
bool LPropertyDialog::OnOK(bool applyOnly)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnOK" );
		lua_pushboolean( m_lua_State, applyOnly );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_BOOLEAN();
#endif

    // the sheet should have the pages apply changes before we tell the world
	_propertySheet->ApplyChanges();

    // this should tell anybody who's watching us that we're done
	PostActionSignal(new KeyValues("ApplyChanges"));

	// default to closing
	return true;
}

//-----------------------------------------------------------------------------
// Purpose: enable/disable the apply button
//-----------------------------------------------------------------------------
void LPropertyDialog::EnableApplyButton(bool bEnable)
{
	_applyButton->SetEnabled(bEnable);
	InvalidateLayout();
}

static int PropertyDialog_AddPage (lua_State *L) {
  PropertyDialog *p = luaL_checkscriptclass<PropertyDialog>(L, 1, "PropertyDialog");
  PropertyPage *pPage = luaL_checkscriptclass<PropertyPage>(L, 2, "PropertyPage");
  p->AddPage(pPage, luaL_checkstring(L, 3));
  return 0;
}
LUAPANEL_SET(PropertyDialog, ApplyChanges, p->ApplyChanges())
LUAPANEL_SET(PropertyDialog, ResetAllData, p->ResetAllData())
LUAPANEL_SET(PropertyDialog, SetApplyButtonVisible, p->SetApplyButtonVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(PropertyDialog, SetCancelButtonVisible, p->SetCancelButtonVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(PropertyDialog, SetOKButtonVisible, p->SetOKButtonVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(PropertyDialog, SetApplyButtonText, p->SetApplyButtonText(luaL_checkstring(L, 2)))
LUAPANEL_SET(PropertyDialog, SetCancelButtonText, p->SetCancelButtonText(luaL_checkstring(L, 2)))
LUAPANEL_SET(PropertyDialog, SetOKButtonText, p->SetOKButtonText(luaL_checkstring(L, 2)))
LUAPANEL_GET(PropertyDialog, GetActivePage, 1, lua_pushpanel(L, p->GetActivePage()))
static int PropertyDialog_EnableApplyButton (lua_State *L) {
  LPropertyDialog *p = luaL_checkpanelclass<LPropertyDialog>(L, 1, "PropertyDialog");
  p->EnableApplyButton(luaL_checkboolean(L, 2) != 0);
  return 0;
}

#define M(name) {#name, PropertyDialog_##name}
static const luaL_Reg PropertyDialogmeta[] = {
  M(AddPage), M(ApplyChanges), M(EnableApplyButton), M(GetActivePage), M(ResetAllData), M(SetApplyButtonText), M(SetApplyButtonVisible), M(SetCancelButtonText), M(SetCancelButtonVisible), M(SetOKButtonText), M(SetOKButtonVisible),
  {NULL, NULL}
};
#undef M

static int luasrc_PropertyDialog (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_checkstring(L, 2);
  lua_pushpanel(L, new LPropertyDialog(pParent, pName, pState));
  return 1;
}

static const luaL_Reg PropertyDialog_funcs[] = {
  {"PropertyDialog", luasrc_PropertyDialog},
  {NULL, NULL}
};

/*
** Open PropertyDialog object
*/
LUALIB_API int luaopen_vgui_PropertyDialog (lua_State *L) {
  luasrc_newpanelclass(L, "PropertyDialog", PropertyDialogmeta, "Frame");
  lua_pop(L, 1);
  luaL_register(L, "vgui", PropertyDialog_funcs);
  lua_pop(L, 1);
  return 0;
}
