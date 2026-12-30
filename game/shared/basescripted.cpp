//===== Copyright Valve Corporation, All rights reserved. ===================//
//
// Purpose: Entities whose behaviour is in lua/entities (from HL2: Sandbox).
//
//===========================================================================//

#include "cbase.h"
#include "basescripted.h"
#include "luamanager.h"
#include "lbaseentity_shared.h"
#ifdef CLIENT_DLL
#include "lc_baseanimating.h"
#else
#include "lbaseanimating.h"
#endif

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

IMPLEMENT_NETWORKCLASS_ALIASED( BaseScripted, DT_BaseScripted )

BEGIN_NETWORK_TABLE( CBaseScripted, DT_BaseScripted )
#ifdef CLIENT_DLL
	RecvPropString( RECVINFO( m_iScriptedClassname ) ),
#else
	SendPropString( SENDINFO( m_iScriptedClassname ) ),
#endif
END_NETWORK_TABLE()

BEGIN_PREDICTION_DATA(	CBaseScripted )
END_PREDICTION_DATA()

// the classes whose OnRemove is running
static CUtlVector< const char * > s_RemovingNames;

bool SB_IsRemovingClass( const char *className )
{
	FOR_EACH_VEC( s_RemovingNames, i )
	{
		if ( !Q_stricmp( s_RemovingNames[i], className ) )
			return true;
	}
	return false;
}

void SB_CallOnRemove( CBaseEntity *pEntity )
{
	if ( !luasrc_canhook() || !luasrc_beginmethod( L, pEntity, "OnRemove" ) )
		return;
	lua_pushentity( L, pEntity );
	s_RemovingNames.AddToTail( pEntity->GetClassname() );
	// a protected call: an error is reported and the removal goes on
	luasrc_pcall( L, 1, 0, 0 );
	s_RemovingNames.Remove( s_RemovingNames.Count() - 1 );
}

void CBaseScripted::UpdateOnRemove( void )
{
	SB_CallOnRemove( this );
	BaseClass::UpdateOnRemove();
}

#ifndef CLIENT_DLL
// Factories stay registered until the game closes: the engine's dictionary has
// no way to take one out again. A class whose script is gone on a later map is
// an entity without a table.
void RegisterScriptedEntity( const char *className )
{
	if ( !EntityFactoryDictionary()->FindFactory( className ) )
		new CEntityFactory<CBaseScripted>( className );
}
#endif

CBaseScripted::CBaseScripted( void )
{
#ifndef CLIENT_DLL
	m_iScriptedClassname.GetForModify()[0] = '\0';
	m_bUsable = false;
#else
	m_iScriptedClassname[0] = '\0';
#endif
}

void CBaseScripted::InitScriptedEntity( void )
{
	if ( !luasrc_canhook() )
		return;

	char className[ 255 ];
#ifdef CLIENT_DLL
	Q_strncpy( className, m_iScriptedClassname, sizeof( className ) );
	// SetClassname keeps the pointer, the member stays
	SetClassname( m_iScriptedClassname );
#else
	Q_strncpy( className, GetClassname(), sizeof( className ) );
	Q_strlower( className );
	Q_strncpy( m_iScriptedClassname.GetForModify(), className, 255 );
	SetClassname( className );

	SetThink( &CBaseScripted::ScriptedThink );
	SetNextThink( gpGlobals->curtime );
	SetTouch( &CBaseScripted::Touch );
#endif

	luasrc_initentitytable( L, this, "entity", className );

	BEGIN_LUA_CALL_ENTITY_METHOD( "Initialize" );
	END_LUA_CALL_ENTITY_METHOD( 0, 0 );

#ifndef CLIENT_DLL
	if ( luasrc_beginmethod( L, this, "Use" ) )
	{
		lua_pop( L, 1 );
		m_bUsable = true;
	}
#endif

#ifdef CLIENT_DLL
	SetNextClientThink( CLIENT_THINK_ALWAYS );
#endif
}

#ifdef CLIENT_DLL
int CBaseScripted::DrawModel( int flags )
{
	BEGIN_LUA_CALL_ENTITY_METHOD( "DrawModel" );
		lua_pushinteger( L, flags );
	END_LUA_CALL_ENTITY_METHOD( 1, 1 );

	RETURN_LUA_INTEGER();

	return BaseClass::DrawModel( flags );
}

void CBaseScripted::OnDataChanged( DataUpdateType_t updateType )
{
	BaseClass::OnDataChanged( updateType );

	if ( updateType == DATA_UPDATE_CREATED && m_iScriptedClassname[0] )
		InitScriptedEntity();
}

const char *CBaseScripted::GetLuaClassname( void )
{
	return m_iScriptedClassname[0] ? m_iScriptedClassname : NULL;
}

void CBaseScripted::ClientThink()
{
	BEGIN_LUA_CALL_ENTITY_METHOD( "ClientThink" );
	END_LUA_CALL_ENTITY_METHOD( 0, 0 );
}
#endif

void CBaseScripted::Spawn( void )
{
	BaseClass::Spawn();

#ifndef CLIENT_DLL
	// one made by its own class's OnRemove could go on for ever
	if ( SB_IsRemovingClass( GetClassname() ) )
	{
		Warning( "%s: cannot be spawned from its own OnRemove\n", GetClassname() );
		UTIL_Remove( this );
		return;
	}
	InitScriptedEntity();
#endif
}

// runs once, a script that wants more calls SetNextThink
void CBaseScripted::ScriptedThink()
{
	BEGIN_LUA_CALL_ENTITY_METHOD( "Think" );
	END_LUA_CALL_ENTITY_METHOD( 0, 0 );
}

#ifndef CLIENT_DLL
int CBaseScripted::ObjectCaps( void )
{
	return BaseClass::ObjectCaps() | ( m_bUsable ? FCAP_IMPULSE_USE : 0 );
}

void CBaseScripted::Use( CBaseEntity *pActivator, CBaseEntity *pCaller, USE_TYPE useType, float value )
{
	BEGIN_LUA_CALL_ENTITY_METHOD( "Use" );
		lua_pushentity( L, pActivator );
		lua_pushentity( L, pCaller );
		lua_pushinteger( L, useType );
		lua_pushnumber( L, value );
	END_LUA_CALL_ENTITY_METHOD( 4, 0 );
	BaseClass::Use( pActivator, pCaller, useType, value );
}
#endif

void CBaseScripted::StartTouch( CBaseEntity *pOther )
{
	BEGIN_LUA_CALL_ENTITY_METHOD( "StartTouch" );
		lua_pushentity( L, pOther );
	END_LUA_CALL_ENTITY_METHOD( 1, 0 );
}

void CBaseScripted::Touch( CBaseEntity *pOther )
{
	BEGIN_LUA_CALL_ENTITY_METHOD( "Touch" );
		lua_pushentity( L, pOther );
	END_LUA_CALL_ENTITY_METHOD( 1, 0 );
}

void CBaseScripted::EndTouch( CBaseEntity *pOther )
{
	BEGIN_LUA_CALL_ENTITY_METHOD( "EndTouch" );
		lua_pushentity( L, pOther );
	END_LUA_CALL_ENTITY_METHOD( 1, 0 );
}

void CBaseScripted::VPhysicsUpdate( IPhysicsObject *pPhysics )
{
	BaseClass::VPhysicsUpdate( pPhysics );

#ifndef CLIENT_DLL
	BEGIN_LUA_CALL_ENTITY_METHOD( "VPhysicsUpdate" );
		lua_pushphysicsobject( L, this );
	END_LUA_CALL_ENTITY_METHOD( 1, 0 );
#endif
}
