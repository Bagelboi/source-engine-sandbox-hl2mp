//=============================================================================//
//
// Purpose: what the hl2sb sandbox gamemode needs from the server: the animated
// entity of the animation tool, removing what piled up on a map, and the Lua
// library "sbox" for both.
//
//=============================================================================//

#include "cbase.h"
#include "BaseAnimatingOverlay.h"
#include "igamesystem.h"
#include "props.h"
#include "ragdoll_shared.h"
#include "lua.hpp"
#include "luamanager.h"
#include "luasrclib.h"
#include "lbaseentity_shared.h"
#include "lbaseplayer_shared.h"
#include "mathlib/lvector.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

//-----------------------------------------------------------------------------
// What the map itself brought: it is never removed or taken over
//-----------------------------------------------------------------------------
class CSandboxMapEntities : public CAutoGameSystem
{
public:
	CSandboxMapEntities() : CAutoGameSystem( "CSandboxMapEntities" ) {}

	virtual void LevelInitPostEntity()
	{
		m_Entities.RemoveAll();
		for ( CBaseEntity *p = gEntList.FirstEnt(); p; p = gEntList.NextEnt( p ) )
		{
			m_Entities.AddToTail( p->GetRefEHandle() );
		}
	}

	virtual void LevelShutdownPostEntity() { m_Entities.RemoveAll(); }

	// it, or anything it hangs on
	bool Contains( CBaseEntity *pEntity )
	{
		for ( CBaseEntity *p = pEntity; p; p = p->GetMoveParent() )
		{
			if ( p->m_iHammerID != 0 || m_Entities.Find( p->GetRefEHandle() ) != m_Entities.InvalidIndex() )
				return true;
		}
		return false;
	}

private:
	CUtlVector< CBaseHandle > m_Entities;
};

static CSandboxMapEntities s_MapEntities;

//-----------------------------------------------------------------------------
// An animated model without physics or AI: the base sequence is layer 0, the
// overlay layers are 1 to MAX_OVERLAYS. Everything loops.
//-----------------------------------------------------------------------------
class CSandboxAnimated : public CBaseAnimatingOverlay
{
public:
	DECLARE_CLASS( CSandboxAnimated, CBaseAnimatingOverlay );

	enum { LAYERS = CBaseAnimatingOverlay::MAX_OVERLAYS + 1 };

	virtual void Spawn()
	{
		SetMoveType( MOVETYPE_NONE );
		SetSolid( SOLID_BBOX );
		// traces (the tool gun) hit it, players walk through: it never traps one
		SetCollisionGroup( COLLISION_GROUP_WEAPON );
		m_takedamage = DAMAGE_NO;

		Vector mins, maxs;
		Bounds( mins, maxs );
		UTIL_SetSize( this, mins, maxs );

		SetNumAnimOverlays( MAX_OVERLAYS );
		StopAll();

		SetThink( &CSandboxAnimated::AnimThink );
		SetNextThink( gpGlobals->curtime + TICK_INTERVAL );
	}

	void Bounds( Vector &mins, Vector &maxs )
	{
		CStudioHdr *pHdr = GetModelPtr();
		mins = pHdr->hull_min();
		maxs = pHdr->hull_max();
		if ( mins == maxs )
		{
			modelinfo->GetModelBounds( GetModel(), mins, maxs );
		}
		mins *= GetModelScale();
		maxs *= GetModelScale();
	}

	// the sequence that shows the model as it was made
	int ReferenceSequence()
	{
		static const char *names[] = { "reference", "ragdoll", "ref" };
		for ( int i = 0; i < ARRAYSIZE( names ); i++ )
		{
			int seq = LookupSequence( names[i] );
			if ( seq >= 0 )
				return seq;
		}
		return 0;
	}

	void DefaultPose()
	{
		ResetSequence( ReferenceSequence() );
		SetCycle( 0 );
		SetPlaybackRate( 0 );

		CStudioHdr *pHdr = GetModelPtr();
		for ( int i = 0; i < pHdr->GetNumPoseParameters(); i++ )
		{
			SetPoseParameter( pHdr, i, 0.0f );
		}
		// the movement blends of player and NPC models stand still in the middle
		int move = LookupPoseParameter( pHdr, "move_x" );
		if ( move >= 0 )
			SetPoseParameter( pHdr, move, 1.0f );
	}

	// sequence -1 empties the layer
	bool SetAnimation( int layer, int sequence )
	{
		CStudioHdr *pHdr = GetModelPtr();
		if ( !pHdr || layer < 0 || layer >= LAYERS || sequence >= pHdr->GetNumSeq() )
			return false;

		if ( layer == 0 )
		{
			if ( sequence < 0 )
			{
				ResetSequence( ReferenceSequence() );
				SetCycle( 0 );
				SetPlaybackRate( 0 );
			}
			else
			{
				ResetSequence( sequence );
				SetCycle( 0 );
				SetPlaybackRate( 1 );
			}
			return true;
		}

		CAnimationLayer *pLayer = GetAnimOverlay( layer - 1 );
		pLayer->Init( this );
		if ( sequence >= 0 )
		{
			pLayer->m_fFlags = ANIM_LAYER_ACTIVE;
			pLayer->m_nSequence = sequence;
			pLayer->m_flWeight = 1;
			pLayer->m_flPlaybackRate = 1;
			pLayer->m_bLooping = true;
			pLayer->m_nOrder = layer - 1;
		}
		return true;
	}

	int GetAnimation( int layer )
	{
		if ( layer == 0 )
			return GetPlaybackRate() != 0 ? GetSequence() : -1;
		if ( layer < 0 || layer >= LAYERS )
			return -1;
		CAnimationLayer *pLayer = GetAnimOverlay( layer - 1 );
		return pLayer->IsActive() ? (int)pLayer->m_nSequence : -1;
	}

	void StopAll()
	{
		for ( int i = 1; i < LAYERS; i++ )
		{
			SetAnimation( i, -1 );
		}
		DefaultPose();
	}

	void AnimThink()
	{
		StudioFrameAdvance();
		// sequences not made to loop start again
		if ( GetPlaybackRate() != 0 && IsSequenceFinished() && !SequenceLoops() )
		{
			int seq = GetSequence();
			ResetSequence( seq );
			SetCycle( 0 );
		}
		SetNextThink( gpGlobals->curtime + TICK_INTERVAL );
	}
};

LINK_ENTITY_TO_CLASS( sb_animated, CSandboxAnimated );

static CSandboxAnimated *ToAnimated( CBaseEntity *pEntity )
{
	return dynamic_cast< CSandboxAnimated * >( pEntity );
}

// an NPC, a ragdoll or a prop with more than one sequence, not the map's
static const char *CannotAnimate( CBaseEntity *pEntity )
{
	if ( !pEntity || pEntity->IsPlayer() || pEntity->entindex() == 0 )
		return "that cannot be animated";
	CBaseAnimating *pAnimating = pEntity->GetBaseAnimating();
	bool bKind = pEntity->IsNPC() || pEntity->ClassMatches( "prop_physics*" ) ||
				 pEntity->ClassMatches( "prop_ragdoll" ) || pEntity->ClassMatches( "prop_dynamic*" );
	if ( !pAnimating || !bKind )
		return "that cannot be animated";
	if ( !pEntity->IsNPC() && s_MapEntities.Contains( pEntity ) )
		return "that belongs to the map";
	CStudioHdr *pHdr = pAnimating->GetModelPtr();
	if ( !pHdr || !pHdr->SequencesAvailable() || pHdr->GetNumSeq() < 2 )
		return "that model has no animations";
	return NULL;
}

// puts an animated copy upright on the ground where the entity was and removes
// the entity
static CSandboxAnimated *Animate( CBaseEntity *pTarget, float yaw )
{
	CBaseAnimating *pOld = pTarget->GetBaseAnimating();

	CSandboxAnimated *pNew = static_cast< CSandboxAnimated * >( CreateEntityByName( "sb_animated" ) );
	if ( !pNew )
		return NULL;

	Vector center = pTarget->WorldSpaceCenter();
	trace_t tr;
	UTIL_TraceLine( center, center - Vector( 0, 0, 4096 ), MASK_SOLID_BRUSHONLY, pTarget, COLLISION_GROUP_NONE, &tr );
	Vector ground = tr.startsolid ? pTarget->GetAbsOrigin() : tr.endpos;

	pNew->SetModel( STRING( pTarget->GetModelName() ) );
	pNew->m_nSkin = pOld->m_nSkin;
	pNew->m_nBody = pOld->m_nBody;
	pNew->SetModelScale( pOld->GetModelScale() );
	pNew->SetRenderColor( pOld->GetRenderColor().r, pOld->GetRenderColor().g, pOld->GetRenderColor().b );
	pNew->SetRenderColorA( pOld->GetRenderColor().a );
	pNew->SetRenderMode( pOld->GetRenderMode() );

	Vector mins, maxs;
	pNew->Bounds( mins, maxs );
	pNew->SetAbsOrigin( Vector( ground.x, ground.y, ground.z - mins.z ) );
	pNew->SetAbsAngles( QAngle( 0, yaw, 0 ) );
	DispatchSpawn( pNew );
	pNew->Activate();

	UTIL_Remove( pTarget );
	return pNew;
}

//-----------------------------------------------------------------------------
// Removing what piled up: NPCs, props, ragdolls, dropped weapons and items,
// projectiles. Never players, what they carry, or anything of the map.
//-----------------------------------------------------------------------------
static bool IsClutter( CBaseEntity *p )
{
	if ( p->IsPlayer() || p->entindex() == 0 || s_MapEntities.Contains( p ) )
		return false;
	for ( CBaseEntity *m = p; m; m = m->GetMoveParent() )
	{
		if ( m->IsPlayer() )
			return false;
	}

	CBaseCombatWeapon *pWeapon = dynamic_cast< CBaseCombatWeapon * >( p );
	if ( pWeapon )
	{
		// a weapon lying around that somebody dropped: a map's own, also a
		// respawned one, is not marked like that
		return !pWeapon->GetOwner() && pWeapon->HasSpawnFlags( SF_NORESPAWN );
	}

	if ( p->IsNPC() )
		return !p->ClassMatches( "npc_bullseye" );

	static const char *classes[] =
	{
		"prop_physics*", "physics_prop", "prop_ragdoll", "hl2mp_ragdoll", "prop_sphere", "sb_animated",
		"item_*", "gib", "raggib", "helicopter_chunk", "npc_grenade_*", "npc_satchel", "npc_tripmine",
		"grenade_*", "rpg_missile", "crossbow_bolt", "prop_combine_ball", "entityflame",
	};
	for ( int i = 0; i < ARRAYSIZE( classes ); i++ )
	{
		if ( p->ClassMatches( classes[i] ) )
			return true;
	}
	return false;
}

//-----------------------------------------------------------------------------
// Lua: sbox
//-----------------------------------------------------------------------------
static int sbox_RemoveClutter( lua_State *L )
{
	int n = 0;
	for ( CBaseEntity *p = gEntList.FirstEnt(); p; p = gEntList.NextEnt( p ) )
	{
		if ( !p->IsMarkedForDeletion() && IsClutter( p ) )
		{
			UTIL_Remove( p );
			n++;
		}
	}
	// decals, client ragdolls and gibs are each client's own
	CReliableBroadcastRecipientFilter filter;
	UserMessageBegin( filter, "SBoxClean" );
	MessageEnd();
	lua_pushinteger( L, n );
	return 1;
}

static int sbox_IsMapEntity( lua_State *L )
{
	lua_pushboolean( L, s_MapEntities.Contains( luaL_checkentity( L, 1 ) ) );
	return 1;
}

static int sbox_CanAnimate( lua_State *L )
{
	const char *pWhy = CannotAnimate( luaL_checkentity( L, 1 ) );
	lua_pushboolean( L, pWhy == NULL );
	if ( !pWhy )
		return 1;
	lua_pushstring( L, pWhy );
	return 2;
}

// sbox.Animate( entity, yaw ) -> the animated entity, or nil and why not
static int sbox_Animate( lua_State *L )
{
	CBaseEntity *pTarget = luaL_checkentity( L, 1 );
	float yaw = luaL_checknumber( L, 2 );
	const char *pWhy = CannotAnimate( pTarget );
	CSandboxAnimated *pNew = pWhy ? NULL : Animate( pTarget, yaw );
	if ( !pNew )
	{
		lua_pushnil( L );
		lua_pushstring( L, pWhy ? pWhy : "could not create it" );
		return 2;
	}
	lua_pushentity( L, pNew );
	return 1;
}

static int sbox_IsAnimated( lua_State *L )
{
	lua_pushboolean( L, ToAnimated( luaL_checkentity( L, 1 ) ) != NULL );
	return 1;
}

static CSandboxAnimated *CheckAnimated( lua_State *L )
{
	CSandboxAnimated *p = ToAnimated( luaL_checkentity( L, 1 ) );
	luaL_argcheck( L, p != NULL, 1, "not an animated entity" );
	return p;
}

// sbox.SetLayer( entity, layer, sequence ): layer 0 is the base, -1 empties
static int sbox_SetLayer( lua_State *L )
{
	CSandboxAnimated *p = CheckAnimated( L );
	lua_pushboolean( L, p->SetAnimation( luaL_checkint( L, 2 ), luaL_checkint( L, 3 ) ) );
	return 1;
}

static int sbox_GetLayer( lua_State *L )
{
	CSandboxAnimated *p = CheckAnimated( L );
	lua_pushinteger( L, p->GetAnimation( luaL_checkint( L, 2 ) ) );
	return 1;
}

static int sbox_GetLayerCycle( lua_State *L )
{
	CSandboxAnimated *p = CheckAnimated( L );
	int layer = luaL_checkint( L, 2 );
	luaL_argcheck( L, layer >= 0 && layer < CSandboxAnimated::LAYERS, 2, "no such layer" );
	lua_pushnumber( L, layer == 0 ? p->GetCycle() : p->GetLayerCycle( layer - 1 ) );
	return 1;
}

static int sbox_StopAll( lua_State *L )
{
	CheckAnimated( L )->StopAll();
	return 0;
}

static int sbox_SequenceCount( lua_State *L )
{
	CBaseAnimating *p = luaL_checkentity( L, 1 )->GetBaseAnimating();
	CStudioHdr *pHdr = p ? p->GetModelPtr() : NULL;
	lua_pushinteger( L, pHdr && pHdr->SequencesAvailable() ? pHdr->GetNumSeq() : 0 );
	return 1;
}

// tells the player's client which entity to list the animations of, and what
// plays on its layers
static int sbox_ShowAnimations( lua_State *L )
{
	CBasePlayer *pPlayer = luaL_checkplayer( L, 1 );
	CSandboxAnimated *p = ToAnimated( luaL_checkentity( L, 2 ) );
	luaL_argcheck( L, p != NULL, 2, "not an animated entity" );
	CSingleUserRecipientFilter filter( pPlayer );
	filter.MakeReliable();
	UserMessageBegin( filter, "SBoxAnim" );
		WRITE_SHORT( p->entindex() );
		for ( int i = 0; i < CSandboxAnimated::LAYERS; i++ )
		{
			WRITE_SHORT( p->GetAnimation( i ) );
		}
	MessageEnd();
	return 0;
}

#ifdef HL2SB
extern char g_szSandboxStepSound[128];
#endif

// sbox.StepSound( player, surface name ) makes the player's footstep on that
// surface and returns what was played
static int sbox_StepSound( lua_State *L )
{
	CBasePlayer *pPlayer = luaL_checkplayer( L, 1 );
	int index = physprops->GetSurfaceIndex( luaL_checkstring( L, 2 ) );
	luaL_argcheck( L, index >= 0, 2, "no such surface" );
	Vector origin = pPlayer->GetAbsOrigin();
	g_szSandboxStepSound[0] = '\0';
	pPlayer->PlayStepSound( origin, physprops->GetSurfaceData( index ), 0.5f, true );
	lua_pushstring( L, g_szSandboxStepSound );
	return 1;
}

static const luaL_Reg sboxlib[] =
{
	{ "Animate", sbox_Animate },
	{ "CanAnimate", sbox_CanAnimate },
	{ "GetLayer", sbox_GetLayer },
	{ "GetLayerCycle", sbox_GetLayerCycle },
	{ "IsAnimated", sbox_IsAnimated },
	{ "IsMapEntity", sbox_IsMapEntity },
	{ "RemoveClutter", sbox_RemoveClutter },
	{ "SequenceCount", sbox_SequenceCount },
	{ "SetLayer", sbox_SetLayer },
	{ "ShowAnimations", sbox_ShowAnimations },
	{ "StepSound", sbox_StepSound },
	{ "StopAll", sbox_StopAll },
	{ NULL, NULL }
};

LUALIB_API int luaopen_sbox( lua_State *L )
{
	luaL_register( L, "sbox", sboxlib );
	return 1;
}
