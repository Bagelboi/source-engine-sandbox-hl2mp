//========= Copyright Valve Corporation, All rights reserved. ============//
//
// Purpose: Weapons whose behaviour is in lua/weapons (from HL2: Sandbox).
//
//=============================================================================//

#include "cbase.h"

#if defined( CLIENT_DLL )
	#include "c_hl2mp_player.h"
#else
	#include "hl2mp_player.h"
#endif

#include "weapon_hl2mpbase_scriptedweapon.h"
#include "ammodef.h"
#include "lbaseentity_shared.h"
#include "lbasecombatweapon_shared.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

IMPLEMENT_NETWORKCLASS_ALIASED( HL2MPScriptedWeapon, DT_HL2MPScriptedWeapon )

BEGIN_NETWORK_TABLE( CHL2MPScriptedWeapon, DT_HL2MPScriptedWeapon )
#ifdef CLIENT_DLL
	RecvPropString( RECVINFO( m_iScriptedClassname ) ),
#else
	SendPropString( SENDINFO( m_iScriptedClassname ) ),
#endif
END_NETWORK_TABLE()

BEGIN_PREDICTION_DATA( CHL2MPScriptedWeapon )
END_PREDICTION_DATA()

#ifndef CLIENT_DLL
BEGIN_DATADESC( CHL2MPScriptedWeapon )
END_DATADESC()

static CUtlVector< CUtlString > s_ScriptedWeapons;

// The factory stays registered until the game closes, see RegisterScriptedEntity
void RegisterScriptedWeapon( const char *className )
{
	if ( !EntityFactoryDictionary()->FindFactory( className ) )
		new CEntityFactory<CHL2MPScriptedWeapon>( className );
	s_ScriptedWeapons.AddToTail( className );
}

void ResetScriptedWeaponList( void )
{
	s_ScriptedWeapons.RemoveAll();
}

void PrecacheScriptedWeapons( void )
{
	for ( int i = 0; i < s_ScriptedWeapons.Count(); i++ )
		UTIL_PrecacheOther( s_ScriptedWeapons[i].Get() );
}
#else
// While a script runs for the local player's own weapon it may do what
// prediction needs, see lentity.cpp.
class CLuaPredictionScope
{
public:
	CLuaPredictionScope( CBaseCombatWeapon *pWeapon )
	{
		bool bLocal = pWeapon->GetOwner() && pWeapon->GetOwner() == C_BasePlayer::GetLocalPlayer();
		m_pPrevious = luasrc_setpredictedweapon( bLocal ? pWeapon : NULL );
	}
	~CLuaPredictionScope() { luasrc_setpredictedweapon( m_pPrevious ); }
private:
	C_BaseEntity *m_pPrevious;
};
#endif

#ifdef CLIENT_DLL
	#define LUA_PREDICTION_SCOPE()	CLuaPredictionScope predictionScope( this )
#else
	#define LUA_PREDICTION_SCOPE()
#endif

CHL2MPScriptedWeapon::CHL2MPScriptedWeapon( void )
{
	m_pLuaWeaponInfo = static_cast< CHL2MPSWeaponInfo * >( CreateWeaponInfo() );
	m_nActivities = 0;
	m_bScriptLoaded = false;
	m_bNoScript = false;
#ifndef CLIENT_DLL
	m_iScriptedClassname.GetForModify()[0] = '\0';
#else
	m_iScriptedClassname[0] = '\0';
#endif
}

CHL2MPScriptedWeapon::~CHL2MPScriptedWeapon( void )
{
	delete m_pLuaWeaponInfo;
}

// The readers below take the script's table from the top of the stack. They
// read raw values, so no script code runs outside a protected call.
static bool GetScriptField( const char *name, int type )
{
	lua_pushstring( L, name );
	lua_rawget( L, -2 );
	if ( type == LUA_TNUMBER ? lua_isnumber( L, -1 ) != 0 : lua_type( L, -1 ) == type )
		return true;
	lua_pop( L, 1 );
	return false;
}

static void ScriptString( const char *name, char *out, int size )
{
	if ( GetScriptField( name, LUA_TSTRING ) )
	{
		Q_strncpy( out, lua_tostring( L, -1 ), size );
		lua_pop( L, 1 );
	}
}

static int ScriptInt( const char *name, int def )
{
	if ( GetScriptField( name, LUA_TNUMBER ) )
	{
		def = (int)lua_tointeger( L, -1 );
		lua_pop( L, 1 );
	}
	return def;
}

extern const char *pWeaponSoundCategories[ NUM_SHOOT_SOUND_TYPES ];

void CHL2MPScriptedWeapon::InitScriptedWeapon( void )
{
	if ( m_bScriptLoaded || !luasrc_canhook() )
		return;

	char className[ MAX_WEAPON_STRING ];
#ifdef CLIENT_DLL
	Q_strncpy( className, m_iScriptedClassname, sizeof( className ) );
	// SetClassname keeps the pointer, the member stays
	SetClassname( m_iScriptedClassname );
#else
	Q_strncpy( className, GetClassname(), sizeof( className ) );
	Q_strlower( className );
	Q_strncpy( m_iScriptedClassname.GetForModify(), className, MAX_WEAPON_STRING );
	SetClassname( className );
#endif
	m_bScriptLoaded = true;

	CHL2MPSWeaponInfo *info = m_pLuaWeaponInfo;
	Q_strncpy( info->szClassName, className, MAX_WEAPON_STRING );
	info->bParsedScript = true;
	Q_strncpy( info->szPrintName, WEAPON_PRINTNAME_MISSING, MAX_WEAPON_STRING );
	info->iMaxClip1 = info->iMaxClip2 = WEAPON_NOCLIP;

	if ( !luasrc_initentitytable( L, this, "weapon", className ) )
	{
#ifdef CLIENT_DLL
		// A server's weapon without its script here has no models, and predicting
		// it crashes the game: leave, and say why.
		m_bNoScript = true;
		Warning( "\nLeft the server: your game does not have the script of its weapon \"%s\".\n"
				 "There is no download. Copy the lua, gamemodes and addons folders of hl2sb "
				 "from the player who hosts.\n\n", className );
		engine->ClientCmd_Unrestricted( "disconnect\nshowconsole\n" );
#endif
		return;
	}

	int top = lua_gettop( L );
	lua_pushentitytable( L, this, true );

	ScriptString( "printname", info->szPrintName, MAX_WEAPON_STRING );
	ScriptString( "viewmodel", info->szViewModel, MAX_WEAPON_STRING );
	ScriptString( "playermodel", info->szWorldModel, MAX_WEAPON_STRING );
	ScriptString( "anim_prefix", info->szAnimationPrefix, MAX_WEAPON_PREFIX );
	info->iSlot = ScriptInt( "bucket", 0 );
	info->iPosition = ScriptInt( "bucket_position", 0 );
	info->iMaxClip1 = ScriptInt( "clip_size", WEAPON_NOCLIP );
	info->iMaxClip2 = ScriptInt( "clip2_size", WEAPON_NOCLIP );
	info->iDefaultClip1 = ScriptInt( "default_clip", info->iMaxClip1 );
	info->iDefaultClip2 = ScriptInt( "default_clip2", info->iMaxClip2 );
	info->iWeight = ScriptInt( "weight", 0 );
	info->iRumbleEffect = ScriptInt( "rumble", -1 );
	info->iFlags = ScriptInt( "item_flags", 0 );
	info->bShowUsageHint = ScriptInt( "showusagehint", 0 ) != 0;
	info->bAutoSwitchTo = ScriptInt( "autoswitchto", 1 ) != 0;
	info->bAutoSwitchFrom = ScriptInt( "autoswitchfrom", 1 ) != 0;
	info->m_bBuiltRightHanded = ScriptInt( "BuiltRightHanded", 1 ) != 0;
	info->m_bAllowFlipping = ScriptInt( "AllowFlipping", 1 ) != 0;
	info->m_bMeleeWeapon = ScriptInt( "MeleeWeapon", 0 ) != 0;
	info->m_iPlayerDamage = ScriptInt( "damage", 0 );

	ScriptString( "primary_ammo", info->szAmmo1, sizeof( info->szAmmo1 ) );
	ScriptString( "secondary_ammo", info->szAmmo2, sizeof( info->szAmmo2 ) );
	if ( !Q_stricmp( info->szAmmo1, "None" ) )
		info->szAmmo1[0] = '\0';
	if ( !Q_stricmp( info->szAmmo2, "None" ) )
		info->szAmmo2[0] = '\0';
	info->iAmmoType = info->szAmmo1[0] ? GetAmmoDef()->Index( info->szAmmo1 ) : -1;
	info->iAmmo2Type = info->szAmmo2[0] ? GetAmmoDef()->Index( info->szAmmo2 ) : -1;

	if ( GetScriptField( "SoundData", LUA_TTABLE ) )
	{
		for ( int i = EMPTY; i < NUM_SHOOT_SOUND_TYPES; i++ )
			ScriptString( pWeaponSoundCategories[i], info->aShootSounds[i], MAX_WEAPON_STRING );
		lua_pop( L, 1 );
	}

	m_nActivities = 0;
	if ( GetScriptField( "m_acttable", LUA_TTABLE ) )
	{
		for ( int i = 1; i <= LUA_MAX_WEAPON_ACTIVITIES; i++ )
		{
			lua_rawgeti( L, -1, i );
			if ( lua_istable( L, -1 ) )
			{
				lua_rawgeti( L, -1, 1 );
				lua_rawgeti( L, -2, 2 );
				lua_rawgeti( L, -3, 3 );
				acttable_t &act = m_acttable[ m_nActivities++ ];
				act.baseAct = lua_tointeger( L, -3 );
				act.weaponAct = lua_tointeger( L, -2 );
				act.required = lua_toboolean( L, -1 ) != 0;
				lua_pop( L, 3 );
			}
			lua_pop( L, 1 );
		}
		lua_pop( L, 1 );
	}
	lua_settop( L, top );

	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "Initialize" );
	END_LUA_CALL_WEAPON_METHOD( 0, 0 );
}

#ifdef CLIENT_DLL
void CHL2MPScriptedWeapon::OnDataChanged( DataUpdateType_t updateType )
{
	// before the base class, which asks for the weapon's data
	if ( updateType == DATA_UPDATE_CREATED && m_iScriptedClassname[0] )
	{
		InitScriptedWeapon();

		BEGIN_LUA_CALL_WEAPON_METHOD( "Precache" );
		END_LUA_CALL_WEAPON_METHOD( 0, 0 );
	}

	BaseClass::OnDataChanged( updateType );
}

const char *CHL2MPScriptedWeapon::GetLuaClassname( void )
{
	return m_iScriptedClassname[0] ? m_iScriptedClassname : NULL;
}
#endif

void CHL2MPScriptedWeapon::Precache( void )
{
#ifndef CLIENT_DLL
	InitScriptedWeapon();
#endif
	BaseClass::Precache();

	const FileWeaponInfo_t &info = GetWpnData();
	m_iPrimaryAmmoType = info.szAmmo1[0] ? GetAmmoDef()->Index( info.szAmmo1 ) : -1;
	m_iSecondaryAmmoType = info.szAmmo2[0] ? GetAmmoDef()->Index( info.szAmmo2 ) : -1;
	if ( info.szAmmo1[0] && m_iPrimaryAmmoType == -1 )
		Msg( "ERROR: Weapon (%s) using undefined primary ammo type (%s)\n", GetClassname(), info.szAmmo1 );
	if ( info.szAmmo2[0] && m_iSecondaryAmmoType == -1 )
		Msg( "ERROR: Weapon (%s) using undefined secondary ammo type (%s)\n", GetClassname(), info.szAmmo2 );

	m_iViewModelIndex = 0;
	m_iWorldModelIndex = 0;
	if ( info.szViewModel[0] )
		m_iViewModelIndex = CBaseEntity::PrecacheModel( info.szViewModel );
	if ( info.szWorldModel[0] )
		m_iWorldModelIndex = CBaseEntity::PrecacheModel( info.szWorldModel );

	for ( int i = 0; i < NUM_SHOOT_SOUND_TYPES; ++i )
	{
		const char *shootsound = GetShootSound( i );
		if ( shootsound && shootsound[0] )
			CBaseEntity::PrecacheScriptSound( shootsound );
	}

#ifndef CLIENT_DLL
	BEGIN_LUA_CALL_WEAPON_METHOD( "Precache" );
	END_LUA_CALL_WEAPON_METHOD( 0, 0 );
#endif
}

const Vector &CHL2MPScriptedWeapon::GetBulletSpread( void )
{
	static Vector cone = VECTOR_CONE_3DEGREES;
	return cone;
}

void CHL2MPScriptedWeapon::PrimaryAttack( void )
{
	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "PrimaryAttack" );
	END_LUA_CALL_WEAPON_METHOD( 0, 0 );
}

void CHL2MPScriptedWeapon::SecondaryAttack( void )
{
	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "SecondaryAttack" );
	END_LUA_CALL_WEAPON_METHOD( 0, 0 );
}

bool CHL2MPScriptedWeapon::Reload( void )
{
	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "Reload" );
	END_LUA_CALL_WEAPON_METHOD( 0, 1 );

	RETURN_LUA_BOOLEAN();

	return BaseClass::Reload();
}

bool CHL2MPScriptedWeapon::Deploy( void )
{
	if ( m_bNoScript )
		return true;

	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "Deploy" );
	END_LUA_CALL_WEAPON_METHOD( 0, 1 );

	RETURN_LUA_BOOLEAN();

	return BaseClass::Deploy();
}

Activity CHL2MPScriptedWeapon::GetDrawActivity( void )
{
	BEGIN_LUA_CALL_WEAPON_METHOD( "GetDrawActivity" );
	END_LUA_CALL_WEAPON_METHOD( 0, 1 );

	RETURN_LUA_ACTIVITY();

	return BaseClass::GetDrawActivity();
}

bool CHL2MPScriptedWeapon::Holster( CBaseCombatWeapon *pSwitchingTo )
{
	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "Holster" );
		lua_pushweapon( L, pSwitchingTo );
	END_LUA_CALL_WEAPON_METHOD( 1, 1 );

	RETURN_LUA_BOOLEAN();

	return BaseClass::Holster( pSwitchingTo );
}

void CHL2MPScriptedWeapon::ItemPostFrame( void )
{
	if ( m_bNoScript )
		return;

	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "ItemPostFrame" );
	END_LUA_CALL_WEAPON_METHOD( 0, 1 );

	RETURN_LUA_NONE();

	BaseClass::ItemPostFrame();
}

void CHL2MPScriptedWeapon::ItemBusyFrame( void )
{
	if ( m_bNoScript )
		return;

	LUA_PREDICTION_SCOPE();
	BEGIN_LUA_CALL_WEAPON_METHOD( "ItemBusyFrame" );
	END_LUA_CALL_WEAPON_METHOD( 0, 1 );

	RETURN_LUA_NONE();

	BaseClass::ItemBusyFrame();
}

#ifndef CLIENT_DLL
int CHL2MPScriptedWeapon::CapabilitiesGet( void )
{
	BEGIN_LUA_CALL_WEAPON_METHOD( "CapabilitiesGet" );
	END_LUA_CALL_WEAPON_METHOD( 0, 1 );

	RETURN_LUA_INTEGER();

	return BaseClass::CapabilitiesGet();
}
#else
int CHL2MPScriptedWeapon::DrawModel( int flags )
{
	BEGIN_LUA_CALL_WEAPON_METHOD( "DrawModel" );
		lua_pushinteger( L, flags );
	END_LUA_CALL_WEAPON_METHOD( 1, 1 );

	RETURN_LUA_INTEGER();

	return BaseClass::DrawModel( flags );
}
#endif
