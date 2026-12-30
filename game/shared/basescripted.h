//========= Copyright Valve Corporation, All rights reserved. ============//
//
// Purpose: Entities whose behaviour is in lua/entities (from HL2: Sandbox).
//          The script's table is the table of values kept for the entity, see
//          lentity.cpp.
//
//=============================================================================//

#ifndef BASESCRIPTED_H
#define BASESCRIPTED_H
#ifdef _WIN32
#pragma once
#endif

#if defined( CLIENT_DLL )
#define CBaseScripted C_BaseScripted
#endif

class CBaseScripted : public CBaseAnimating
{
public:
	DECLARE_CLASS( CBaseScripted, CBaseAnimating );
	DECLARE_PREDICTABLE();
	DECLARE_NETWORKCLASS();

	CBaseScripted();

	void	InitScriptedEntity( void );

	void	ScriptedThink( void );
	void	Spawn( void );
	virtual void	UpdateOnRemove( void );
	void	StartTouch( CBaseEntity *pOther );
	void	Touch( CBaseEntity *pOther );
	void	EndTouch( CBaseEntity *pOther );
	virtual void VPhysicsUpdate( IPhysicsObject *pPhysics );

#ifndef CLIENT_DLL
	// a script with a Use method can be used with +use
	virtual int ObjectCaps( void );
	virtual void Use( CBaseEntity *pActivator, CBaseEntity *pCaller, USE_TYPE useType, float value );
#endif

#ifdef CLIENT_DLL
	virtual int DrawModel( int flags );
	virtual void	ClientThink();
	virtual void	OnDataChanged( DataUpdateType_t updateType );
	virtual const char *GetLuaClassname( void );
#endif

private:
	CBaseScripted( const CBaseScripted & ); // not defined, not accessible

#ifdef CLIENT_DLL
	char m_iScriptedClassname[ 255 ];
#else
	CNetworkString( m_iScriptedClassname, 255 );
	bool m_bUsable;
#endif
};

// calls the script's OnRemove, if it has one
void SB_CallOnRemove( CBaseEntity *pEntity );
bool SB_IsRemovingClass( const char *className );

#ifndef CLIENT_DLL
void RegisterScriptedEntity( const char *szClassname );
#endif

#endif // BASESCRIPTED_H
