//===========================================================================//
//
// Purpose: sb_text3d, a text in the world that every player sees, and the Lua
//          table sbtext that makes and changes it. lua/includes/modules/
//          text3d.lua is what scripts use. It is parented like any entity.
//
//===========================================================================//

#include "cbase.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "lbaseentity_shared.h"
#include "mathlib/lvector.h"
#include "lColor.h"
#include "sb_text3d_shared.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

class CSBText3D : public CBaseEntity
{
public:
	DECLARE_CLASS( CSBText3D, CBaseEntity );
	DECLARE_SERVERCLASS();

	CSBText3D();
	virtual ~CSBText3D();
	virtual void Spawn() { SetSolid( SOLID_NONE ); SetMoveType( MOVETYPE_NONE ); }
	// sent to everyone, wherever they stand: a parented text has no model to cull by
	virtual int UpdateTransmitState() { return SetTransmitState( FL_EDICT_ALWAYS ); }

	CNetworkString( m_szText, SB_TEXT3D_LENGTH );
	CNetworkVar( int, m_iColor );
	CNetworkVar( float, m_flSize );
	CNetworkVar( int, m_iFont );
	CNetworkVar( int, m_iFacing );
	CNetworkQAngle( m_angFace );
	CNetworkVar( bool, m_bRelative );
	CNetworkVar( bool, m_bDoubleSided );
	CNetworkVar( float, m_flMaxDistance );

	static int s_nCount;
};

int CSBText3D::s_nCount = 0;

LINK_ENTITY_TO_CLASS( sb_text3d, CSBText3D );

IMPLEMENT_SERVERCLASS_ST( CSBText3D, DT_SBText3D )
	SendPropString( SENDINFO( m_szText ) ),
	SendPropInt( SENDINFO( m_iColor ), 32 ),
	SendPropFloat( SENDINFO( m_flSize ), 0, SPROP_NOSCALE ),
	SendPropInt( SENDINFO( m_iFont ), 4, SPROP_UNSIGNED ),
	SendPropInt( SENDINFO( m_iFacing ), 2, SPROP_UNSIGNED ),
	SendPropQAngles( SENDINFO( m_angFace ), 13 ),
	SendPropBool( SENDINFO( m_bRelative ) ),
	SendPropBool( SENDINFO( m_bDoubleSided ) ),
	SendPropFloat( SENDINFO( m_flMaxDistance ), 0, SPROP_NOSCALE ),
END_SEND_TABLE()

CSBText3D::CSBText3D()
{
	m_szText.GetForModify()[0] = 0;
	m_iColor = -1;	// white
	m_flSize = 8;
	m_iFont = 0;
	m_iFacing = SB_TEXT3D_BILLBOARD;
	m_angFace = vec3_angle;
	m_bRelative = false;
	m_bDoubleSided = true;
	m_flMaxDistance = 2048;
	s_nCount++;
}

CSBText3D::~CSBText3D()
{
	s_nCount--;
}

static CSBText3D *CheckText( lua_State *L, int narg )
{
	CSBText3D *pText = dynamic_cast< CSBText3D * >( luaL_checkentity( L, narg ) );
	if ( !pText )
		luaL_argerror( L, narg, "not a sb_text3d" );
	return pText;
}

static float CheckNumber( lua_State *L, int narg, float low, float high )
{
	float value = (float)luaL_checknumber( L, narg );
	// also false for not-a-number
	if ( !( value >= low && value <= high ) )
		luaL_argerror( L, narg, "out of range" );
	return value;
}

// sbtext.Create(): the entity, or nil when there are as many as may be
static int sbtext_Create( lua_State *L )
{
	CBaseEntity *pEntity = NULL;
	if ( CSBText3D::s_nCount < SB_TEXT3D_MAX && gEntList.NumberOfEdicts() < MAX_EDICTS - 128 )
		pEntity = CreateEntityByName( "sb_text3d" );
	if ( !pEntity )
		return 0;
	DispatchSpawn( pEntity );
	lua_pushentity( L, pEntity );
	return 1;
}

static int sbtext_SetText( lua_State *L )
{
	CSBText3D *pText = CheckText( L, 1 );
	const char *text = luaL_checkstring( L, 2 );
	char cut[SB_TEXT3D_LENGTH];
	V_strncpy( cut, text, sizeof( cut ) );
	Q_strncpy( pText->m_szText.GetForModify(), cut, SB_TEXT3D_LENGTH );
	return 0;
}

static int sbtext_GetText( lua_State *L )
{
	lua_pushstring( L, CheckText( L, 1 )->m_szText.Get() );
	return 1;
}

static int sbtext_SetColor( lua_State *L )
{
	CSBText3D *pText = CheckText( L, 1 );
	lua_Color &color = luaL_checkcolor( L, 2 );
	pText->m_iColor = color.r() | ( color.g() << 8 ) | ( color.b() << 16 ) | ( (unsigned)color.a() << 24 );
	return 0;
}

static int sbtext_SetSize( lua_State *L )
{
	CheckText( L, 1 )->m_flSize = CheckNumber( L, 2, 0.1f, 512 );
	return 0;
}

static int sbtext_SetFont( lua_State *L )
{
	CSBText3D *pText = CheckText( L, 1 );
	pText->m_iFont = luaL_checkoption( L, 2, NULL, g_SBText3DFontNames );
	return 0;
}

// sbtext.SetFacing( text, "billboard" | "upright" | "fixed", angle, relative )
static int sbtext_SetFacing( lua_State *L )
{
	static const char *const modes[] = { "fixed", "billboard", "upright", NULL };
	CSBText3D *pText = CheckText( L, 1 );
	int mode = luaL_checkoption( L, 2, NULL, modes );
	if ( !lua_isnoneornil( L, 3 ) )
		pText->m_angFace = luaL_checkangle( L, 3 );
	if ( !lua_isnoneornil( L, 4 ) )
		pText->m_bRelative = lua_toboolean( L, 4 ) != 0;
	pText->m_iFacing = mode;
	return 0;
}

static int sbtext_SetDoubleSided( lua_State *L )
{
	CheckText( L, 1 )->m_bDoubleSided = lua_toboolean( L, 2 ) != 0;
	return 0;
}

static int sbtext_SetMaxDistance( lua_State *L )
{
	CheckText( L, 1 )->m_flMaxDistance = CheckNumber( L, 2, 0, 65536 );
	return 0;
}

// sbtext.SetParent( text, entity or nil, offset ): the offset is in the parent's
// own directions
static int sbtext_SetParent( lua_State *L )
{
	CSBText3D *pText = CheckText( L, 1 );
	if ( lua_isnoneornil( L, 2 ) )
	{
		pText->SetParent( NULL );
		return 0;
	}
	CBaseEntity *pParent = luaL_checkentity( L, 2 );
	luaL_argcheck( L, pParent && pParent != pText && pParent->edict() && pParent->entindex() > 0, 2, "not an entity a text can follow" );
	luaL_argcheck( L, !dynamic_cast< CSBText3D * >( pParent ), 2, "a text cannot follow a text" );
	Vector offset = lua_isnoneornil( L, 3 ) ? vec3_origin : luaL_checkvector( L, 3 );
	pText->SetParent( pParent );
	pText->SetLocalOrigin( offset );
	pText->SetLocalAngles( vec3_angle );
	return 0;
}

#define M(name) { #name, sbtext_##name }
static const luaL_Reg sbtextlib[] = {
	M(Create), M(SetText), M(GetText), M(SetColor), M(SetSize), M(SetFont), M(SetFacing),
	M(SetDoubleSided), M(SetMaxDistance), M(SetParent),
	{ NULL, NULL }
};
#undef M

LUALIB_API int luaopen_sbtext( lua_State *L )
{
	luaL_register( L, "sbtext", sbtextlib );
	return 1;
}
