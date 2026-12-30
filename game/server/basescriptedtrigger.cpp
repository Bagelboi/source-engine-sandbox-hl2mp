//===== Copyright Valve Corporation, All rights reserved. ===================//
//
// Purpose: Triggers whose behaviour is in lua/entities (from HL2: Sandbox).
//
//===========================================================================//

#include "cbase.h"
#include "basescriptedtrigger.h"
#include "basescripted.h"
#include "luamanager.h"
#include "lbaseentity_shared.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

BEGIN_DATADESC( CBaseScriptedTrigger )
	DEFINE_THINKFUNC( ScriptedThink ),
END_DATADESC()

void RegisterScriptedTrigger( const char *className )
{
	if ( !EntityFactoryDictionary()->FindFactory( className ) )
		new CEntityFactory<CBaseScriptedTrigger>( className );
}

void CBaseScriptedTrigger::Spawn()
{
	BaseClass::Spawn();

	// one made by its own class's OnRemove could go on for ever
	if ( SB_IsRemovingClass( GetClassname() ) )
	{
		Warning( "%s: cannot be spawned from its own OnRemove\n", GetClassname() );
		UTIL_Remove( this );
		return;
	}

	// one placed in a map has a brush model, one a script makes sets its own size
	if ( GetModelName() != NULL_STRING )
		InitTrigger();

	char className[ 255 ];
	Q_strncpy( className, GetClassname(), sizeof( className ) );
	Q_strlower( className );
	SetClassname( className );

	SetThink( &CBaseScriptedTrigger::ScriptedThink );
	SetNextThink( gpGlobals->curtime );
	SetTouch( &CBaseScriptedTrigger::Touch );

	if ( !luasrc_canhook() )
		return;
	luasrc_initentitytable( L, this, "entity", className );

	BEGIN_LUA_CALL_TRIGGER_METHOD( "Initialize" );
	END_LUA_CALL_TRIGGER_METHOD( 0, 0 );
}

void CBaseScriptedTrigger::UpdateOnRemove()
{
	SB_CallOnRemove( this );
	BaseClass::UpdateOnRemove();
}

bool CBaseScriptedTrigger::PassesTriggerFilters( CBaseEntity *pOther )
{
	BEGIN_LUA_CALL_TRIGGER_METHOD( "PassesTriggerFilters" );
		lua_pushentity( L, pOther );
	END_LUA_CALL_TRIGGER_METHOD( 1, 1 );

	RETURN_LUA_BOOLEAN();

	return BaseClass::PassesTriggerFilters( pOther );
}

void CBaseScriptedTrigger::ScriptedThink()
{
	BEGIN_LUA_CALL_TRIGGER_METHOD( "Think" );
	END_LUA_CALL_TRIGGER_METHOD( 0, 0 );
}

// the script decides what happens, the trigger keeps its list and map outputs
void CBaseScriptedTrigger::StartTouch( CBaseEntity *pOther )
{
	BaseClass::StartTouch( pOther );
	if ( !PassesTriggerFilters( pOther ) )
		return;

	BEGIN_LUA_CALL_TRIGGER_METHOD( "StartTouch" );
		lua_pushentity( L, pOther );
	END_LUA_CALL_TRIGGER_METHOD( 1, 0 );
}

void CBaseScriptedTrigger::Touch( CBaseEntity *pOther )
{
	if ( !PassesTriggerFilters( pOther ) )
		return;

	BEGIN_LUA_CALL_TRIGGER_METHOD( "Touch" );
		lua_pushentity( L, pOther );
	END_LUA_CALL_TRIGGER_METHOD( 1, 0 );
}

void CBaseScriptedTrigger::EndTouch( CBaseEntity *pOther )
{
	bool bTouching = IsTouching( pOther );
	BaseClass::EndTouch( pOther );
	if ( !bTouching )
		return;

	BEGIN_LUA_CALL_TRIGGER_METHOD( "EndTouch" );
		lua_pushentity( L, pOther );
	END_LUA_CALL_TRIGGER_METHOD( 1, 0 );
}
