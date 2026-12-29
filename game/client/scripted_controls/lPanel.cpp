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
#include "scripted_controls/lPanel.h"
#include <vgui/IInput.h>
#include <vgui/IPanel.h>
#include <vgui/IVGui.h>
#include <vgui/Cursor.h>

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

LPanel::LPanel(Panel *parent, const char *panelName, lua_State *L) : Panel(parent, panelName), CLuaPanel(L, this)
{
	m_bDerma = false;
	m_hKeyFocus = 0;
}

//-----------------------------------------------------------------------------
// Purpose: Screen size change notification handler
//-----------------------------------------------------------------------------
void LPanel::OnScreenSizeChanged(int nOldWide, int nOldTall)
{
	BaseClass::OnScreenSizeChanged(nOldWide, nOldTall);

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnScreenSizeChanged" );
		lua_pushinteger( m_lua_State, nOldWide );
		lua_pushinteger( m_lua_State, nOldTall );
	END_LUA_CALL_PANEL_METHOD( 2, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LPanel::PaintBorder()
{
	BaseClass::PaintBorder();

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "PaintBorder" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}


//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LPanel::PaintBackground()
{ 
	BaseClass::PaintBackground();

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "PaintBackground" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LPanel::Paint()
{
#ifdef LUA_SDK
	int wide, tall;
	GetSize( wide, tall );
	BEGIN_LUA_CALL_PANEL_METHOD( "Paint" );
		lua_pushinteger( m_lua_State, wide );
		lua_pushinteger( m_lua_State, tall );
	END_LUA_CALL_PANEL_METHOD( 2, 0 );
	if ( m_bDerma )
	{
		// drawn after Paint, so a script that replaces Paint keeps the text
		BEGIN_LUA_CALL_PANEL_METHOD( "DermaPaintOver" );
			lua_pushinteger( m_lua_State, wide );
			lua_pushinteger( m_lua_State, tall );
		END_LUA_CALL_PANEL_METHOD( 2, 0 );
	}
#endif
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LPanel::PostChildPaint()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "PostChildPaint" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: Draws a black rectangle around the panel.
//-----------------------------------------------------------------------------
void LPanel::PaintBuildOverlay()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "PaintBuildOverlay" );
	END_LUA_CALL_PANEL_METHOD( 0, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::PaintBuildOverlay();
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LPanel::OnChildAdded(VPANEL child)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnChildAdded" );
		lua_pushpanel( m_lua_State, child );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnChildAdded(child);
}

//-----------------------------------------------------------------------------
// Purpose: default message handler
//-----------------------------------------------------------------------------
void LPanel::OnSizeChanged(int newWide, int newTall)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnSizeChanged" );
		lua_pushinteger( m_lua_State, newWide );
		lua_pushinteger( m_lua_State, newTall );
	END_LUA_CALL_PANEL_METHOD( 2, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnSizeChanged(newWide, newTall);
}

//-----------------------------------------------------------------------------
// Purpose: Called every frame the panel is visible, designed to be overridden
//-----------------------------------------------------------------------------
void LPanel::OnThink()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnThink" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

// input messages handlers (designed for override)
void LPanel::OnCursorMoved(int x, int y)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnCursorMoved" );
		lua_pushinteger( m_lua_State, x );
		lua_pushinteger( m_lua_State, y );
	END_LUA_CALL_PANEL_METHOD( 2, 0 );
#endif
}

void LPanel::OnCursorEntered()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnCursorEntered" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

void LPanel::OnCursorExited()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnCursorExited" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

void LPanel::OnMousePressed(MouseCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMousePressed" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 0 );
#endif
}

void LPanel::OnMouseDoublePressed(MouseCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMouseDoublePressed" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 0 );
#endif
}

void LPanel::OnMouseTriplePressed(MouseCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMouseTriplePressed" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 0 );
#endif
}

void LPanel::OnMouseReleased(MouseCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMouseReleased" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 0 );
#endif
}

void LPanel::OnMouseWheeled(int delta)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMouseWheeled" );
		lua_pushinteger( m_lua_State, delta );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	// Derma says "handled" with true, the older scripts with false
	if ( m_bDerma && luasrc_canhookpanel( m_lua_State ) && lua_isboolean( m_lua_State, -1 ) &&
		 lua_toboolean( m_lua_State, -1 ) )
	{
		lua_pop( m_lua_State, 1 );
		return;
	}
	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnMouseWheeled(delta);
}

// base implementation forwards Key messages to the Panel's parent - override to 'swallow' the input
void LPanel::OnKeyCodePressed(KeyCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKeyCodePressed" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnKeyCodePressed(code);
}

void LPanel::OnKeyCodeTyped(KeyCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKeyCodeTyped" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnKeyCodeTyped(code);
}

void LPanel::OnKeyCodeReleased(KeyCode code)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKeyCodeReleased" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnKeyCodeReleased(code);
}

void LPanel::OnKeyFocusTicked()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKeyFocusTicked" );
	END_LUA_CALL_PANEL_METHOD( 0, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnKeyFocusTicked();
}

void LPanel::OnMouseFocusTicked()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMouseFocusTicked" );
	END_LUA_CALL_PANEL_METHOD( 0, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnMouseFocusTicked();
}

//-----------------------------------------------------------------------------
// Purpose: Called after a panel requests focus to fix up the whole chain
//-----------------------------------------------------------------------------
void LPanel::OnRequestFocus(VPANEL subFocus, VPANEL defaultPanel)
{
	if ( m_bDerma )
	{
		if ( subFocus && subFocus != GetVPanel() && !ipanel()->IsPopup( subFocus ) )
			m_hKeyFocus = ivgui()->PanelToHandle( subFocus );
		else
			m_hKeyFocus = 0;
		if ( IsPopup() && IsMouseInputEnabled() )
			MoveToFront();
	}

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnRequestFocus" );
		lua_pushpanel( m_lua_State, subFocus );
		lua_pushpanel( m_lua_State, defaultPanel );
	END_LUA_CALL_PANEL_METHOD( 2, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnRequestFocus(subFocus, defaultPanel);
}

VPANEL LPanel::GetCurrentKeyFocus()
{
	if ( !m_bDerma || !m_hKeyFocus )
		return BaseClass::GetCurrentKeyFocus();

	// still there, still inside this panel and shown
	VPANEL focus = ivgui()->HandleToPanel( m_hKeyFocus );
	for ( VPANEL up = focus; up; up = ipanel()->GetParent( up ) )
	{
		if ( up == GetVPanel() )
			return focus;
		if ( !ipanel()->IsVisible( up ) )
			break;
	}
	return NULL;
}

//-----------------------------------------------------------------------------
// Purpose: Called when a panel loses it's mouse capture
//-----------------------------------------------------------------------------
void LPanel::OnMouseCaptureLost()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMouseCaptureLost" );
	END_LUA_CALL_PANEL_METHOD( 0, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnMouseCaptureLost();
}

void LPanel::PerformLayout()
{
#ifdef LUA_SDK
	int wide, tall;
	GetSize( wide, tall );
	if ( m_bDerma )
	{
		// docked children are placed before the script's own layout
		BEGIN_LUA_CALL_PANEL_METHOD( "DermaLayout" );
		END_LUA_CALL_PANEL_METHOD( 0, 0 );
	}
	BEGIN_LUA_CALL_PANEL_METHOD( "PerformLayout" );
		lua_pushinteger( m_lua_State, wide );
		lua_pushinteger( m_lua_State, tall );
	END_LUA_CALL_PANEL_METHOD( 2, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: Called when a panel receives a command message from another panel
//-----------------------------------------------------------------------------
void LPanel::OnCommand(const char *command)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnCommand" );
		lua_pushstring( m_lua_State, command );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif
	BaseClass::OnCommand( command );
}

//-----------------------------------------------------------------------------
// Purpose: panel gained focus message
//-----------------------------------------------------------------------------
void LPanel::OnSetFocus()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnSetFocus" );
	END_LUA_CALL_PANEL_METHOD( 0, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnSetFocus();
}

//-----------------------------------------------------------------------------
// Purpose: panel lost focus message
//-----------------------------------------------------------------------------
void LPanel::OnKillFocus()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKillFocus" );
	END_LUA_CALL_PANEL_METHOD( 0, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnKillFocus();
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void LPanel::ApplySchemeSettings(IScheme *pScheme)
{
	BaseClass::ApplySchemeSettings(pScheme);

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "ApplySchemeSettings" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}


//-----------------------------------------------------------------------------
// Purpose: Loads panel details from the resource info
//-----------------------------------------------------------------------------
void LPanel::ApplySettings(KeyValues *inResourceData)
{
	BaseClass::ApplySettings( inResourceData );

#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "ApplySettings" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: called whenever the panel moves
//-----------------------------------------------------------------------------
void LPanel::OnMove()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMove" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: empty function
//-----------------------------------------------------------------------------
void LPanel::OnTick()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnTick" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif
}

//-----------------------------------------------------------------------------
// Purpose: Handles a message
//			Dispatches the message to a set of message maps
//-----------------------------------------------------------------------------
void LPanel::OnMessage(const KeyValues *params, VPANEL ifromPanel)
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnMessage" );
		lua_pushpanel( m_lua_State, ifromPanel );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );

	RETURN_LUA_PANEL_NONE();
#endif

	BaseClass::OnMessage( params, ifromPanel );
}

//-----------------------------------------------------------------------------
// Purpose: Called to delete the panel
//-----------------------------------------------------------------------------
void LPanel::OnDelete()
{
#ifdef LUA_SDK
	BEGIN_LUA_CALL_PANEL_METHOD( "OnDelete" );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
#endif

	BaseClass::OnDelete();
}

static int luasrc_Panel (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_optstring(L, 2, NULL);
  lua_pushpanel(L, new LPanel(pParent, pName, pState));
  return 1;
}

LUAPANEL_SET(LPanel, SetDerma, p->m_bDerma = luaL_checkboolean(L, 2) != 0)

// the mouse keeps reporting to the panel while a button is held, for dragging
static int Panel_MouseCapture (lua_State *L) {
  Panel *p = luaL_checkscriptpanel(L, 1);
  if (!luaL_checkboolean(L, 2)) {
    if (vgui::input()->GetMouseCapture() == p->GetVPanel())
      vgui::input()->SetMouseCapture(NULL);
  }
  else if (p->IsVisible())
    vgui::input()->SetMouseCapture(p->GetVPanel());
  return 0;
}

static int Panel_SetCursor (lua_State *L) {
  static const char *const names[] = { "arrow", "ibeam", "hand", "sizewe", "sizens", "sizenwse", "sizeall", "no", "waitarrow", NULL };
  static const HCursor cursors[] = { dc_arrow, dc_ibeam, dc_hand, dc_sizewe, dc_sizens, dc_sizenwse, dc_sizeall, dc_no, dc_waitarrow };
  Panel *p = luaL_checkscriptpanel(L, 1);
  p->SetCursor(cursors[luaL_checkoption(L, 2, NULL, names)]);
  return 0;
}

// key codes and mouse buttons by name, as in Garry's Mod
static void RegisterButtonCodes (lua_State *L) {
#define K(name) lua_pushinteger(L, name); lua_setglobal(L, #name);
  K(KEY_NONE) K(KEY_0) K(KEY_1) K(KEY_2) K(KEY_3) K(KEY_4)
  K(KEY_5) K(KEY_6) K(KEY_7) K(KEY_8) K(KEY_9) K(KEY_A)
  K(KEY_B) K(KEY_C) K(KEY_D) K(KEY_E) K(KEY_F) K(KEY_G)
  K(KEY_H) K(KEY_I) K(KEY_J) K(KEY_K) K(KEY_L) K(KEY_M)
  K(KEY_N) K(KEY_O) K(KEY_P) K(KEY_Q) K(KEY_R) K(KEY_S)
  K(KEY_T) K(KEY_U) K(KEY_V) K(KEY_W) K(KEY_X) K(KEY_Y)
  K(KEY_Z) K(KEY_PAD_0) K(KEY_PAD_1) K(KEY_PAD_2) K(KEY_PAD_3) K(KEY_PAD_4)
  K(KEY_PAD_5) K(KEY_PAD_6) K(KEY_PAD_7) K(KEY_PAD_8) K(KEY_PAD_9) K(KEY_PAD_DIVIDE)
  K(KEY_PAD_MULTIPLY) K(KEY_PAD_MINUS) K(KEY_PAD_PLUS) K(KEY_PAD_ENTER) K(KEY_PAD_DECIMAL) K(KEY_LBRACKET)
  K(KEY_RBRACKET) K(KEY_SEMICOLON) K(KEY_APOSTROPHE) K(KEY_BACKQUOTE) K(KEY_COMMA) K(KEY_PERIOD)
  K(KEY_SLASH) K(KEY_BACKSLASH) K(KEY_MINUS) K(KEY_EQUAL) K(KEY_ENTER) K(KEY_SPACE)
  K(KEY_BACKSPACE) K(KEY_TAB) K(KEY_CAPSLOCK) K(KEY_NUMLOCK) K(KEY_ESCAPE) K(KEY_SCROLLLOCK)
  K(KEY_INSERT) K(KEY_DELETE) K(KEY_HOME) K(KEY_END) K(KEY_PAGEUP) K(KEY_PAGEDOWN)
  K(KEY_BREAK) K(KEY_LSHIFT) K(KEY_RSHIFT) K(KEY_LALT) K(KEY_RALT) K(KEY_LCONTROL)
  K(KEY_RCONTROL) K(KEY_LWIN) K(KEY_RWIN) K(KEY_APP) K(KEY_UP) K(KEY_LEFT)
  K(KEY_DOWN) K(KEY_RIGHT) K(KEY_F1) K(KEY_F2) K(KEY_F3) K(KEY_F4)
  K(KEY_F5) K(KEY_F6) K(KEY_F7) K(KEY_F8) K(KEY_F9) K(KEY_F10)
  K(KEY_F11) K(KEY_F12) K(MOUSE_LEFT) K(MOUSE_RIGHT) K(MOUSE_MIDDLE)
#undef K
}

static const luaL_Reg Panel_derma[] = {
  {"MouseCapture", Panel_MouseCapture},
  {"SetCursor", Panel_SetCursor},
  {"SetDerma", LPanel_SetDerma},
  {NULL, NULL}
};

static const luaL_Reg Panel_funcs[] = {
  {"Panel", luasrc_Panel},
  {NULL, NULL}
};

/*
** Open vgui.Panel
*/
LUALIB_API int luaopen_vgui_Panel (lua_State *L) {
  // added to the class every panel value has
  luaL_getmetatable(L, "Panel");
  luaL_register(L, NULL, Panel_derma);
  lua_pop(L, 1);
  RegisterButtonCodes(L);
  luaL_register(L, "vgui", Panel_funcs);
  lua_pop(L, 1);
  return 0;
}
