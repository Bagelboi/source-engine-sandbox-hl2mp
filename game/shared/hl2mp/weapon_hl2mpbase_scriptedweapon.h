//========= Copyright Valve Corporation, All rights reserved. ============//
//
// Purpose: Weapons whose behaviour is in lua/weapons (from HL2: Sandbox).
//
//=============================================================================//

#ifndef WEAPON_HL2MPBASE_SCRIPTEDWEAPON_H
#define WEAPON_HL2MPBASE_SCRIPTEDWEAPON_H
#ifdef _WIN32
#pragma once
#endif

#include "weapon_hl2mpbasehlmpcombatweapon.h"
#include "luamanager.h"

#if defined( CLIENT_DLL )
	#define CHL2MPScriptedWeapon C_HL2MPScriptedWeapon
#endif

class CHL2MPScriptedWeapon : public CBaseHL2MPCombatWeapon
{
public:
	DECLARE_CLASS( CHL2MPScriptedWeapon, CBaseHL2MPCombatWeapon );
	DECLARE_NETWORKCLASS();
	DECLARE_PREDICTABLE();
#ifndef CLIENT_DLL
	DECLARE_DATADESC();
#endif

	CHL2MPScriptedWeapon();
	~CHL2MPScriptedWeapon();

	virtual bool	IsScripted( void ) const { return true; }

	virtual void	Precache( void );
	void			InitScriptedWeapon( void );

	virtual void	PrimaryAttack( void );
	virtual void	SecondaryAttack( void );
	virtual Activity GetDrawActivity( void );
	virtual void	ItemPostFrame( void );
	virtual void	ItemBusyFrame( void );
	virtual bool	Reload( void );
	virtual bool	Deploy( void );
	virtual bool	Holster( CBaseCombatWeapon *pSwitchingTo );
	virtual const Vector &GetBulletSpread( void );

	virtual acttable_t *ActivityList( void ) { return m_acttable; }
	virtual int ActivityListCount( void ) { return m_nActivities; }

	// filled from the script's table, in place of a scripts/weapon_*.txt
	virtual const FileWeaponInfo_t &GetWpnData( void ) const { return *m_pLuaWeaponInfo; }

#ifndef CLIENT_DLL
	virtual int		CapabilitiesGet( void );
#else
	virtual void	OnDataChanged( DataUpdateType_t updateType );
	virtual int		DrawModel( int flags );
	virtual const char *GetLuaClassname( void );
#endif

private:
	CHL2MPScriptedWeapon( const CHL2MPScriptedWeapon & );

	CHL2MPSWeaponInfo *m_pLuaWeaponInfo;
	acttable_t		m_acttable[ LUA_MAX_WEAPON_ACTIVITIES ];
	int				m_nActivities;
	bool			m_bScriptLoaded;
	bool			m_bNoScript;	// client: the server's script is not here

#ifdef CLIENT_DLL
	char m_iScriptedClassname[ MAX_WEAPON_STRING ];
#else
	CNetworkString( m_iScriptedClassname, MAX_WEAPON_STRING );
#endif
};

#ifndef CLIENT_DLL
void RegisterScriptedWeapon( const char *szClassname );
void ResetScriptedWeaponList( void );
// precaches the models and sounds of the weapons of this map
void PrecacheScriptedWeapons( void );
#endif

#endif // WEAPON_HL2MPBASE_SCRIPTEDWEAPON_H
