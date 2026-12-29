//=============================================================================//
//
// Purpose: Lua functions of every entity to pose its face, named as in Garry's
// Mod. They work on NPCs, players, animated figures and prop_ragdolls. On the
// server everybody sees it, on the client only that player.
//
//=============================================================================//

#include "cbase.h"
#include "sb_face.h"
#include "lua.hpp"
#include "luamanager.h"
#include "luasrclib.h"
#include "lbaseentity_shared.h"
#include "mathlib/lvector.h"
#ifdef CLIENT_DLL
#include "c_baseflex.h"
#else
#include "baseflex.h"
#include "physics_prop_ragdoll.h"
#endif

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

#ifdef CLIENT_DLL
#define CBaseFlex C_BaseFlex
#endif

static CUtlVector< SandboxFace_t > s_Faces;

SandboxFace_t *SB_GetFace( CBaseEntity *pEntity )
{
	for ( int i = 0; i < s_Faces.Count(); i++ )
	{
		if ( s_Faces[i].m_hEntity == pEntity->GetRefEHandle() )
			return s_Faces[i].m_nModelIndex == pEntity->GetModelIndex() ? &s_Faces[i] : NULL;
	}
	return NULL;
}

static void DropFace( CBaseEntity *pEntity )
{
	for ( int i = s_Faces.Count() - 1; i >= 0; i-- )
	{
		// those of removed entities too
		if ( !s_Faces[i].m_hEntity.Get() || s_Faces[i].m_hEntity == pEntity->GetRefEHandle() )
			s_Faces.FastRemove( i );
	}
}

static SandboxFace_t *NeedFace( CBaseEntity *pEntity )
{
	SandboxFace_t *pFace = SB_GetFace( pEntity );
	if ( pFace )
		return pFace;
	DropFace( pEntity );
	pFace = &s_Faces[ s_Faces.AddToTail() ];
	memset( pFace->m_bHeld, 0, sizeof( pFace->m_bHeld ) );
	memset( pFace->m_flWeight, 0, sizeof( pFace->m_flWeight ) );
	pFace->m_hEntity = pEntity->GetRefEHandle();
	pFace->m_nModelIndex = pEntity->GetModelIndex();
	pFace->m_bEyes = false;
	pFace->m_vecEyes.Init();
	return pFace;
}

static CStudioHdr *FaceModel( CBaseEntity *pEntity )
{
	CBaseAnimating *pAnimating = pEntity->GetBaseAnimating();
	CStudioHdr *pHdr = pAnimating ? pAnimating->GetModelPtr() : NULL;
	return pHdr && pHdr->numflexcontrollers() > 0 ? pHdr : NULL;
}

static bool CanPose( CBaseEntity *pEntity )
{
#ifdef CLIENT_DLL
	return dynamic_cast< CBaseFlex * >( pEntity ) || SB_RagdollFlexWeights( pEntity );
#else
	return dynamic_cast< CBaseFlex * >( pEntity ) || dynamic_cast< CRagdollProp * >( pEntity );
#endif
}

// a controller by its number (from 0) or name, -1 if the model has none like it
static int CheckFlex( lua_State *L, int narg, CStudioHdr *pHdr )
{
	int count = pHdr ? MIN( pHdr->numflexcontrollers(), MAXSTUDIOFLEXCTRL ) : 0;
	if ( lua_type( L, narg ) == LUA_TNUMBER )
	{
		int i = lua_tointeger( L, narg );
		return i >= 0 && i < count ? i : -1;
	}
	const char *pName = luaL_checkstring( L, narg );
	for ( int i = 0; i < count; i++ )
	{
		if ( !Q_stricmp( pHdr->pFlexcontroller( LocalFlexController_t( i ) )->pszName(), pName ) )
			return i;
	}
	return -1;
}

#ifndef CLIENT_DLL
// the entity's own, networked weight
static void SendWeight( CBaseEntity *pEntity, int i, float flWeight )
{
	if ( CBaseFlex *pFlex = dynamic_cast< CBaseFlex * >( pEntity ) )
		pFlex->SetFlexWeight( LocalFlexController_t( i ), flWeight );
	else if ( CRagdollProp *pRagdoll = dynamic_cast< CRagdollProp * >( pEntity ) )
		pRagdoll->m_flFlexWeight.Set( i, flWeight );
}

static void SendEyes( CBaseEntity *pEntity, const Vector &vecEyes )
{
	if ( CBaseFlex *pFlex = dynamic_cast< CBaseFlex * >( pEntity ) )
		pFlex->SetViewtarget( vecEyes );
	else if ( CRagdollProp *pRagdoll = dynamic_cast< CRagdollProp * >( pEntity ) )
		pRagdoll->m_vecEyeTarget = vecEyes;
}
#endif

static int CBaseEntity_GetFlexNum( lua_State *L )
{
	CStudioHdr *pHdr = FaceModel( luaL_checkentity( L, 1 ) );
	lua_pushinteger( L, pHdr ? MIN( pHdr->numflexcontrollers(), MAXSTUDIOFLEXCTRL ) : 0 );
	return 1;
}

static int CBaseEntity_GetFlexName( lua_State *L )
{
	CStudioHdr *pHdr = FaceModel( luaL_checkentity( L, 1 ) );
	int i = CheckFlex( L, 2, pHdr );
	if ( i < 0 )
		return 0;
	lua_pushstring( L, pHdr->pFlexcontroller( LocalFlexController_t( i ) )->pszName() );
	return 1;
}

static int CBaseEntity_GetFlexIDByName( lua_State *L )
{
	int i = CheckFlex( L, 2, FaceModel( luaL_checkentity( L, 1 ) ) );
	if ( i < 0 )
		return 0;
	lua_pushinteger( L, i );
	return 1;
}

static int CBaseEntity_GetFlexBounds( lua_State *L )
{
	CStudioHdr *pHdr = FaceModel( luaL_checkentity( L, 1 ) );
	int i = CheckFlex( L, 2, pHdr );
	if ( i < 0 )
		return 0;
	mstudioflexcontroller_t *pFlex = pHdr->pFlexcontroller( LocalFlexController_t( i ) );
	lua_pushnumber( L, pFlex->min );
	lua_pushnumber( L, pFlex->max );
	return 2;
}

static int CBaseEntity_GetFlexWeight( lua_State *L )
{
	CBaseEntity *pEntity = luaL_checkentity( L, 1 );
	int i = CheckFlex( L, 2, FaceModel( pEntity ) );
	if ( i < 0 )
		return 0;
	SandboxFace_t *pFace = SB_GetFace( pEntity );
	float flWeight = 0.0f;
	if ( pFace && pFace->m_bHeld[i] )
		flWeight = pFace->m_flWeight[i];
	else if ( CBaseFlex *pFlex = dynamic_cast< CBaseFlex * >( pEntity ) )
		flWeight = pFlex->GetFlexWeight( LocalFlexController_t( i ) );
#ifdef CLIENT_DLL
	else if ( float *pWeights = SB_RagdollFlexWeights( pEntity ) )
		flWeight = pWeights[i];
#endif
	lua_pushnumber( L, flWeight );
	return 1;
}

// SetFlexWeight( flex, weight ): true, or false if this face cannot be posed or
// has no such controller. Without a weight the controller is let go.
static int CBaseEntity_SetFlexWeight( lua_State *L )
{
	CBaseEntity *pEntity = luaL_checkentity( L, 1 );
	CStudioHdr *pHdr = FaceModel( pEntity );
	int i = CheckFlex( L, 2, pHdr );
	bool bHold = !lua_isnoneornil( L, 3 );
	float flWeight = bHold ? luaL_checknumber( L, 3 ) : 0.0f;
	luaL_argcheck( L, IsFinite( flWeight ), 3, "not a number" );
	if ( i < 0 || !CanPose( pEntity ) )
	{
		lua_pushboolean( L, false );
		return 1;
	}

	mstudioflexcontroller_t *pFlex = pHdr->pFlexcontroller( LocalFlexController_t( i ) );
	if ( pFlex->max > pFlex->min )
		flWeight = clamp( flWeight, pFlex->min, pFlex->max );

	SandboxFace_t *pFace = bHold ? NeedFace( pEntity ) : SB_GetFace( pEntity );
	if ( pFace )
	{
		pFace->m_bHeld[i] = false;	// or the entity would refuse it from here too
#ifndef CLIENT_DLL
		SendWeight( pEntity, i, flWeight );
#endif
		pFace->m_bHeld[i] = bHold;
		pFace->m_flWeight[i] = flWeight;
	}
	lua_pushboolean( L, true );
	return 1;
}

// SetEyeTarget( position ): what the eyes look at. Without one they are let go.
static int CBaseEntity_SetEyeTarget( lua_State *L )
{
	CBaseEntity *pEntity = luaL_checkentity( L, 1 );
	bool bHold = !lua_isnoneornil( L, 2 );
	Vector vecEyes = bHold ? luaL_checkvector( L, 2 ) : vec3_origin;
	luaL_argcheck( L, vecEyes.IsValid(), 2, "not a position" );
	bool bCan = CanPose( pEntity );
	SandboxFace_t *pFace = !bCan ? NULL : bHold ? NeedFace( pEntity ) : SB_GetFace( pEntity );
	if ( pFace )
	{
		pFace->m_bEyes = false;
#ifndef CLIENT_DLL
		SendEyes( pEntity, vecEyes );
#endif
		pFace->m_bEyes = bHold;
		pFace->m_vecEyes = vecEyes;
	}
	lua_pushboolean( L, bCan );
	return 1;
}

// lets go of the whole face
static int CBaseEntity_ClearFlex( lua_State *L )
{
	CBaseEntity *pEntity = luaL_checkentity( L, 1 );
#ifndef CLIENT_DLL
	if ( SandboxFace_t *pFace = SB_GetFace( pEntity ) )
	{
		SandboxFace_t face = *pFace;
		DropFace( pEntity );
		for ( int i = 0; i < MAXSTUDIOFLEXCTRL; i++ )
		{
			if ( face.m_bHeld[i] )
				SendWeight( pEntity, i, 0.0f );
		}
		if ( face.m_bEyes )
			SendEyes( pEntity, vec3_origin );
	}
#endif
	DropFace( pEntity );
	return 0;
}

static const luaL_Reg facemeta[] =
{
	{ "ClearFlex", CBaseEntity_ClearFlex },
	{ "GetFlexBounds", CBaseEntity_GetFlexBounds },
	{ "GetFlexIDByName", CBaseEntity_GetFlexIDByName },
	{ "GetFlexName", CBaseEntity_GetFlexName },
	{ "GetFlexNum", CBaseEntity_GetFlexNum },
	{ "GetFlexWeight", CBaseEntity_GetFlexWeight },
	{ "SetEyeTarget", CBaseEntity_SetEyeTarget },
	{ "SetFlexWeight", CBaseEntity_SetFlexWeight },
	{ NULL, NULL }
};

// adds them to the methods of all entities
LUALIB_API int luaopen_sbface( lua_State *L )
{
	s_Faces.RemoveAll();	// the scripts that held them are gone
	luaL_getmetatable( L, LUA_BASEENTITYLIBNAME );
	luaL_register( L, NULL, facemeta );
	lua_pop( L, 1 );
	return 0;
}
