//========= Copyright Valve Corporation, All rights reserved. ============//
//
// Purpose: 
//
// $NoKeywords: $
//=============================================================================//
#include "cbase.h"
#include "vgui_int.h"
#include "ienginevgui.h"
#ifdef LUA_SDK
#include <vgui_controls/Panel.h>
#include "clientmode_shared.h"
#endif

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void VGUI_CreateClientDLLRootPanel( void )
{
	// Just using PANEL_ROOT in HL2 right now
}

//-----------------------------------------------------------------------------
// Purpose: 
//-----------------------------------------------------------------------------
void VGUI_DestroyClientDLLRootPanel( void )
{
}

//-----------------------------------------------------------------------------
// Purpose: Game specific root panel
// Output : vgui::Panel
//-----------------------------------------------------------------------------
vgui::VPANEL VGui_GetClientDLLRootPanel( void )
{
	vgui::VPANEL root = enginevgui->GetPanel( PANEL_CLIENTDLL );
	return root;
}

#ifdef LUA_SDK
static vgui::Panel *s_pGameUIRootPanel = NULL;

void VGUI_CreateGameUIRootPanel( void )
{
	s_pGameUIRootPanel = new vgui::Panel( NULL, "ScriptedBaseGameUIPanel" );
	s_pGameUIRootPanel->SetParent( enginevgui->GetPanel( PANEL_GAMEUIDLL ) );
	s_pGameUIRootPanel->SetPaintEnabled( false );
	s_pGameUIRootPanel->SetPaintBorderEnabled( false );
	s_pGameUIRootPanel->SetPaintBackgroundEnabled( false );
	// it covers the screen and must not take clicks from the menu, the
	// dialogs on it are popups with input of their own
	s_pGameUIRootPanel->SetMouseInputEnabled( false );
	s_pGameUIRootPanel->SetKeyBoardInputEnabled( false );
	s_pGameUIRootPanel->SetBounds( 0, 0, ScreenWidth(), ScreenHeight() );
}

void VGUI_DestroyGameUIRootPanel( void )
{
	delete s_pGameUIRootPanel;
	s_pGameUIRootPanel = NULL;
}

vgui::Panel *VGui_GetGameUIPanel( void )
{
	return s_pGameUIRootPanel;
}

vgui::Panel *VGui_GetClientLuaRootPanel( void )
{
	ClientModeShared *pMode = static_cast< ClientModeShared * >( GetClientModeNormal() );
	return pMode ? pMode->m_pClientLuaPanel : NULL;
}
#endif
