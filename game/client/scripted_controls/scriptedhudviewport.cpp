//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: calls the HudViewportPaint hook under the HUD
//
//===========================================================================//

#include "cbase.h"
#include "scriptedhudviewport.h"
#include "luamanager.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

CScriptedHudViewport::CScriptedHudViewport() : BaseClass( NULL, "CScriptedHudViewport" )
{
	SetKeyBoardInputEnabled( false );
	SetMouseInputEnabled( false );
	SetPaintBackgroundEnabled( false );
	SetProportional( true );
}

void CScriptedHudViewport::SetParent( VPANEL parent )
{
	BaseClass::SetParent( parent );
	// parenting to a non proportional panel clears this
	BaseClass::SetProportional( true );
}

void CScriptedHudViewport::Paint()
{
	BEGIN_LUA_CALL_HOOK( "HudViewportPaint" );
	END_LUA_CALL_HOOK( 0, 0 );
}
