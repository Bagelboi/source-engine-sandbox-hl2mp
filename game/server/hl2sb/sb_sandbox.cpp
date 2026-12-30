//=============================================================================//
//
// Purpose: what the hl2sb sandbox gamemode needs from the server: the animated
// entity of the animation tool, removing what piled up on a map, and the Lua
// library "sbox" for both.
//
//=============================================================================//

#include "cbase.h"
#include "BaseAnimatingOverlay.h"
#include "baseflex.h"
#include "igamesystem.h"
#include "props.h"
#include "ragdoll_shared.h"
#include "lua.hpp"
#include "luamanager.h"
#include "luasrclib.h"
#include "lbaseentity_shared.h"
#include "lbaseplayer_shared.h"
#include "mathlib/lvector.h"
#include "physics_shared.h"
#include "vcollide_parse.h"
#include "networkstringtable_gamedll.h"
#include "sb_modelindex.h"
#include "sb_effects.h"
#include "sb_extras_core.h"
#include "physics_prop_ragdoll.h"
#include "takedamageinfo.h"
#include "qlimits.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

// Set by the tool gun's script (weapon_toolgun/shared.lua). Declared here and
// not by the script: a player who joins gets the server's value while
// connecting, before any script has run.
static ConVar sb_gmod9_toolgun( "sb_gmod9_toolgun", "1", FCVAR_REPLICATED, "The server has GMod 9's tool gun" );

//-----------------------------------------------------------------------------
// What the map itself brought: it is never removed or taken over
//-----------------------------------------------------------------------------
class CSandboxMapEntities : public CAutoGameSystem
{
public:
	CSandboxMapEntities() : CAutoGameSystem( "CSandboxMapEntities" ) {}

	virtual void LevelInitPreEntity()
	{
		// while the map loads rather than at the first spawn
		s_Models.Build();
	}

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
class CSandboxAnimated : public CBaseFlex
{
public:
	DECLARE_CLASS( CSandboxAnimated, CBaseFlex );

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

	// sbox.SetHealth: it takes damage, and at 0 becomes a ragdoll
	void SetBreakable( int health )
	{
		m_takedamage = DAMAGE_YES;
		SetMaxHealth( health );
		SetHealth( health );
	}

	virtual void TraceAttack( const CTakeDamageInfo &info, const Vector &vecDir, trace_t *ptr, CDmgAccumulator *pAccumulator )
	{
		// where the ragdoll is pushed
		m_nForceBone = ptr->physicsbone;
		BaseClass::TraceAttack( info, vecDir, ptr, pAccumulator );
	}

	virtual int OnTakeDamage( const CTakeDamageInfo &info )
	{
		if ( m_takedamage != DAMAGE_YES || info.GetDamage() <= 0 || GetHealth() <= 0 )
			return 0;
		SetHealth( GetHealth() - MAX( (int)info.GetDamage(), 1 ) );
		if ( GetHealth() > 0 )
			return 1;

		m_takedamage = DAMAGE_NO;
		CBaseEntity *pRagdoll = NULL;
		vcollide_t *pCollide = modelinfo->GetVCollide( GetModelIndex() );
		if ( pCollide && pCollide->solidCount > 0 )
			pRagdoll = CreateServerRagdoll( this, m_nForceBone, info, COLLISION_GROUP_INTERACTIVE_DEBRIS );
		if ( L )
		{
			BEGIN_LUA_CALL_HOOK( "AnimatedKilled" );
				lua_pushentity( L, this );
				lua_pushentity( L, pRagdoll );
				lua_pushentity( L, info.GetAttacker() );
			END_LUA_CALL_HOOK( 3, 0 );
		}
		UTIL_Remove( this );
		return 1;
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

	// a layer that plays once, at full weight until told otherwise
	void PlayOnce( int layer, int sequence )
	{
		if ( SetAnimation( layer, sequence ) && sequence >= 0 )
			GetAnimOverlay( layer - 1 )->m_bLooping = false;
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

//-----------------------------------------------------------------------------
// A model without collision data as a physics prop: it is a prop_physics in all
// but its body, which Lua gives it with sbox.InitBoxPhysics.
//-----------------------------------------------------------------------------
class CSandboxBoxProp : public CPhysicsProp
{
public:
	DECLARE_CLASS( CSandboxBoxProp, CPhysicsProp );

	virtual void Spawn()
	{
		BaseClass::Spawn();
		SetClassname( "prop_physics" );
	}
	virtual bool OverridePropdata() { return true; }
	virtual bool CreateVPhysics() { return true; }

	bool InitBox( const Vector &mins, const Vector &maxs, float mass )
	{
		VPhysicsDestroyObject();
		UTIL_SetSize( this, mins, maxs );
		IPhysicsObject *pObject = PhysModelCreateOBB( this, mins, maxs, GetAbsOrigin(), GetAbsAngles(), false );
		if ( !pObject )
			return false;
		VPhysicsSetObject( pObject );
		SetMoveType( MOVETYPE_VPHYSICS );
		SetSolid( SOLID_OBB );
		pObject->SetMass( mass );
		pObject->Wake();
		return true;
	}
};

LINK_ENTITY_TO_CLASS( sb_boxprop, CSandboxBoxProp );

//-----------------------------------------------------------------------------
// An effect: a model that only stands there. No collision, no gravity; the
// physics gun moves it by its origin.
//-----------------------------------------------------------------------------
class CSandboxEffect;
static CUtlVector< CSandboxEffect * > s_Effects;

class CSandboxEffect : public CBaseAnimating
{
public:
	DECLARE_CLASS( CSandboxEffect, CBaseAnimating );
	DECLARE_SERVERCLASS();

	CSandboxEffect() { s_Effects.AddToTail( this ); }
	virtual ~CSandboxEffect() { s_Effects.FindAndRemove( this ); }

	virtual void Spawn()
	{
		PrecacheModel( STRING( GetModelName() ) );
		SetModel( STRING( GetModelName() ) );
		SetMoveType( MOVETYPE_NONE );
		SetSolid( SOLID_NONE );
		AddEffects( EF_NOSHADOW );
		m_takedamage = DAMAGE_NO;
	}
};

LINK_ENTITY_TO_CLASS( sb_effect, CSandboxEffect );

IMPLEMENT_SERVERCLASS_ST( CSandboxEffect, DT_SandboxEffect )
END_SEND_TABLE()

bool SB_IsEffect( CBaseEntity *pEntity )
{
	return dynamic_cast< CSandboxEffect * >( pEntity ) != NULL;
}

CBaseEntity *SB_AimedEffect( const Vector &start, const Vector &forward, float maxDistance, float *pDistance )
{
	CBaseEntity *pBest = NULL;
	FOR_EACH_VEC( s_Effects, i )
	{
		float distance;
		if ( !s_Effects[i]->IsMarkedForDeletion() && SB_AimsAt( start, forward, s_Effects[i]->GetAbsOrigin(), &distance ) &&
			 distance <= maxDistance )
		{
			maxDistance = *pDistance = distance;
			pBest = s_Effects[i];
		}
	}
	return pBest;
}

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
		"sb_effect", "item_*", "gib", "raggib", "helicopter_chunk", "npc_grenade_*", "npc_satchel", "npc_tripmine",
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

// the layers for the sb_extras module (sbox.PlayGesture). The handles are its
// only hold on the entity, which may be gone by the next frame
static CSandboxAnimated *FromHandle( unsigned long ent )
{
	return ToAnimated( gEntList.GetBaseEntity( CBaseHandle( ent ) ) );
}

unsigned long SB_AnimatedCheck( lua_State *L, int idx )
{
	CSandboxAnimated *p = ToAnimated( luaL_checkentity( L, idx ) );
	luaL_argcheck( L, p != NULL, idx, "not an animated entity" );
	return p->GetRefEHandle().ToInt();
}

int SB_AnimatedLayerCount()
{
	return CSandboxAnimated::LAYERS - 1;
}

int SB_AnimatedSequenceCount( unsigned long ent )
{
	CSandboxAnimated *p = FromHandle( ent );
	CStudioHdr *pHdr = p ? p->GetModelPtr() : NULL;
	return pHdr ? pHdr->GetNumSeq() : 0;
}

bool SB_AnimatedLayerInfo( unsigned long ent, int layer, SBLayer *info )
{
	CSandboxAnimated *p = FromHandle( ent );
	if ( !p || layer < 1 || layer >= CSandboxAnimated::LAYERS )
		return false;
	CAnimationLayer *pLayer = p->GetAnimOverlay( layer - 1 );
	info->active = pLayer->IsActive();
	info->looping = pLayer->m_bLooping;
	info->sequence = pLayer->m_nSequence;
	info->cycle = pLayer->m_flCycle;
	info->seconds = info->active ? p->SequenceDuration( info->sequence ) : 0;
	return true;
}

void SB_AnimatedLayerPlayOnce( unsigned long ent, int layer, int sequence )
{
	CSandboxAnimated *p = FromHandle( ent );
	if ( p && layer >= 1 )
		p->PlayOnce( layer, sequence );
}

void SB_AnimatedLayerWeight( unsigned long ent, int layer, float weight )
{
	CSandboxAnimated *p = FromHandle( ent );
	if ( p && layer >= 1 && layer < CSandboxAnimated::LAYERS )
		p->GetAnimOverlay( layer - 1 )->m_flWeight = weight;
}

// sbox.SetHealth( figure, health ): damageable from now on, see the hook
// AnimatedKilled( figure, ragdoll or NULL, attacker )
static int sbox_SetHealth( lua_State *L )
{
	CSandboxAnimated *p = CheckAnimated( L );
	int health = luaL_checkint( L, 2 );
	luaL_argcheck( L, health > 0 && health <= 1000000, 2, "1 to 1000000" );
	p->SetBreakable( health );
	return 0;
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

// models one map can have, with room left for the game's own
#define SB_MODEL_SLOTS	( MAX_MODELS - 256 )

// sbox.ModelInfo( model ): precaches it. { solids, ragdoll, mins, maxs }, or
// nil and why not
static int sbox_ModelInfo( lua_State *L )
{
	const char *pModel = luaL_checkstring( L, 1 );
	const char *pWhy = NULL;
	int index = -1;
	if ( Q_strnicmp( pModel, "models/", 7 ) || !filesystem->FileExists( pModel, "GAME" ) )
		pWhy = "no such model";
	else
	{
		index = modelinfo->GetModelIndex( pModel );
		if ( index < 0 )
		{
			INetworkStringTable *pTable = networkstringtable->FindTable( "modelprecache" );
			if ( pTable && pTable->GetNumStrings() >= SB_MODEL_SLOTS )
				pWhy = "this map has no room for more models";
			else
			{
				bool allowed = CBaseEntity::IsPrecacheAllowed();
				CBaseEntity::SetAllowPrecache( true );
				index = CBaseEntity::PrecacheModel( pModel );
				CBaseEntity::SetAllowPrecache( allowed );
			}
		}
	}
	const model_t *pData = index >= 0 ? modelinfo->GetModel( index ) : NULL;
	if ( !pWhy && !pData )
		pWhy = "it would not load";
	if ( pWhy )
	{
		lua_pushnil( L );
		lua_pushstring( L, pWhy );
		return 2;
	}

	Vector mins, maxs;
	modelinfo->GetModelBounds( pData, mins, maxs );
	vcollide_t *pCollide = modelinfo->GetVCollide( index );
	lua_createtable( L, 0, 4 );
	lua_pushinteger( L, pCollide ? pCollide->solidCount : 0 );
	lua_setfield( L, -2, "solids" );
	lua_pushboolean( L, pCollide && pCollide->solidCount > 1 && pCollide->pKeyValues &&
					 V_stristr( pCollide->pKeyValues, "ragdollconstraint" ) );
	lua_setfield( L, -2, "ragdoll" );
	lua_pushvector( L, mins );
	lua_setfield( L, -2, "mins" );
	lua_pushvector( L, maxs );
	lua_setfield( L, -2, "maxs" );
	return 1;
}

// sbox.InitBoxPhysics( sb_boxprop, mins, maxs, mass ) -> true if it has a body
static int sbox_InitBoxPhysics( lua_State *L )
{
	CSandboxBoxProp *p = dynamic_cast< CSandboxBoxProp * >( luaL_checkentity( L, 1 ) );
	luaL_argcheck( L, p != NULL, 1, "not an sb_boxprop" );
	Vector mins = luaL_checkvector( L, 2 ), maxs = luaL_checkvector( L, 3 );
	float mass = luaL_checknumber( L, 4 );
	bool sane = mass >= 1 && mass <= 50000;
	for ( int i = 0; i < 3; i++ )
	{
		sane = sane && maxs[i] - mins[i] >= 0.5f && maxs[i] - mins[i] <= 4096;
	}
	lua_pushboolean( L, sane && p->InitBox( mins, maxs, mass ) );
	return 1;
}

// sbox.FindEffect( player ) -> the effect whose origin the player aims at
static int sbox_FindEffect( lua_State *L )
{
	CBasePlayer *pPlayer = luaL_checkplayer( L, 1 );
	Vector forward;
	pPlayer->EyeVectors( &forward );
	float distance;
	CBaseEntity *p = SB_AimedEffect( pPlayer->Weapon_ShootPosition(), forward, 4096, &distance );
	if ( p )
		lua_pushentity( L, p );
	else
		lua_pushnil( L );
	return 1;
}

bool SB_PhysgunGrab( CBasePlayer *pPlayer, CBaseEntity **ppObject, int *pPhysicsBone, Vector *pPoint );

// sbox.PhysgunGrab( player ) -> entity, physics object (from 0), the point on it
// that the beam holds; nothing if the physgun holds nothing
static int sbox_PhysgunGrab( lua_State *L )
{
	CBaseEntity *pObject;
	int bone;
	Vector point;
	if ( !SB_PhysgunGrab( luaL_checkplayer( L, 1 ), &pObject, &bone, &point ) )
		return 0;
	lua_pushentity( L, pObject );
	lua_pushinteger( L, bone );
	lua_pushvector( L, point );
	return 3;
}

// sbox.PhysicsPositions( entity ) -> where each of its physics objects is; the
// n-th is physics object n-1
static int sbox_PhysicsPositions( lua_State *L )
{
	IPhysicsObject *list[VPHYSICS_MAX_OBJECT_LIST_COUNT];
	int count = luaL_checkentity( L, 1 )->VPhysicsGetObjectList( list, ARRAYSIZE( list ) );
	lua_createtable( L, count, 0 );
	for ( int i = 0; i < count; i++ )
	{
		Vector position;
		list[i]->GetPosition( &position, NULL );
		lua_pushvector( L, position );
		lua_rawseti( L, -2, i + 1 );
	}
	return 1;
}

// sbox.NPCWeapon( npc ) -> the class of the weapon it holds and the rounds in
// it; nothing if it holds none
static int sbox_NPCWeapon( lua_State *L )
{
	CBaseCombatCharacter *p = luaL_checkentity( L, 1 )->MyCombatCharacterPointer();
	CBaseCombatWeapon *pWeapon = p ? p->GetActiveWeapon() : NULL;
	if ( !pWeapon )
		return 0;
	lua_pushstring( L, pWeapon->GetClassname() );
	lua_pushinteger( L, pWeapon->m_iClip1 );
	return 2;
}

// sbox.SetBodygroups( entity, "B010000000" ): a digit for each body group
static int sbox_SetBodygroups( lua_State *L )
{
	CBaseAnimating *p = luaL_checkentity( L, 1 )->GetBaseAnimating();
	const char *s = luaL_checkstring( L, 2 );
	if ( p && s[0] == 'B' )
	{
		for ( int i = 0; s[i + 1] && i < p->GetNumBodyGroups(); i++ )
		{
			int value = s[i + 1] - '0';
			if ( value >= 0 && value < p->GetBodygroupCount( i ) )
				p->SetBodygroup( i, value );
		}
	}
	return 0;
}

static const luaL_Reg sboxlib[] =
{
	{ "Animate", sbox_Animate },
	{ "CanAnimate", sbox_CanAnimate },
	{ "FindEffect", sbox_FindEffect },
	{ "FindModel", sbox_FindModel },
	{ "GetLayer", sbox_GetLayer },
	{ "GetLayerCycle", sbox_GetLayerCycle },
	{ "IsAnimated", sbox_IsAnimated },
	{ "InitBoxPhysics", sbox_InitBoxPhysics },
	{ "IsMapEntity", sbox_IsMapEntity },
	{ "ModelInfo", sbox_ModelInfo },
	{ "NPCWeapon", sbox_NPCWeapon },
	{ "PhysgunGrab", sbox_PhysgunGrab },
	{ "PhysicsPositions", sbox_PhysicsPositions },
	{ "ModelKey", sbox_ModelKey },
	{ "Models", sbox_Models },
	{ "RemoveClutter", sbox_RemoveClutter },
	{ "SequenceCount", sbox_SequenceCount },
	{ "SetBodygroups", sbox_SetBodygroups },
	{ "SetHealth", sbox_SetHealth },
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
