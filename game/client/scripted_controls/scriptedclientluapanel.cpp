//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: the panel scripts put their own panels in
//
//===========================================================================//

#include "cbase.h"
#include "scriptedclientluapanel.h"
#include "luamanager.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

CScriptedClientLuaPanel::CScriptedClientLuaPanel() : BaseClass( NULL, "CScriptedClientLuaPanel" )
{
	SetKeyBoardInputEnabled( false );
	SetMouseInputEnabled( false );
	SetPaintBackgroundEnabled( false );
	SetProportional( true );
}

void CScriptedClientLuaPanel::SetParent( VPANEL parent )
{
	BaseClass::SetParent( parent );
	// parenting to a non proportional panel clears this
	BaseClass::SetProportional( true );
}

void CScriptedClientLuaPanel::Paint()
{
}
