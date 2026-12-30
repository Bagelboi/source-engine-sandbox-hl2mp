//===========================================================================//
//
// Purpose: sbaudio.Play{ url =, players =, pos =, entity =, volume =, delay = }
//          and sbaudio.Stop( id ). Only the address is sent; every client
//          downloads and plays it itself (game/client/hl2sb/sb_audio.cpp).
//
//===========================================================================//

#include "cbase.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "lbaseentity_shared.h"
#include "mathlib/lvector.h"
#include "recipientfilter.h"
#include "sb_extras_core.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

// a user message holds 255 bytes
#define SB_AUDIO_URL_LENGTH		190

static int s_nSound;

static void Send( lua_State *L, CRecipientFilter &filter, int id, const char *url, float startAt, bool b3D,
				  const Vector &pos, int entity, float volume )
{
	filter.MakeReliable();
	UserMessageBegin( filter, "SBAudio" );
		WRITE_SHORT( id );
		WRITE_STRING( url );
		if ( url[0] )
		{
			WRITE_FLOAT( startAt );
			WRITE_BYTE( b3D ? 1 : 0 );
			WRITE_VEC3COORD( pos );
			WRITE_SHORT( entity );
			WRITE_BYTE( (int)( volume * 255 ) );
		}
	MessageEnd();
}

// players: nil for everyone, a player or a list of them
static void Recipients( lua_State *L, int index, CRecipientFilter &filter )
{
	if ( lua_isnil( L, index ) )
		filter.AddAllPlayers();
	else if ( lua_istable( L, index ) )
	{
		for ( int i = 1; i <= (int)lua_objlen( L, index ); i++ )
		{
			lua_rawgeti( L, index, i );
			CBasePlayer *pPlayer = ToBasePlayer( luaL_checkentity( L, -1 ) );
			if ( pPlayer )
				filter.AddRecipient( pPlayer );
			lua_pop( L, 1 );
		}
	}
	else
	{
		CBasePlayer *pPlayer = ToBasePlayer( luaL_checkentity( L, index ) );
		if ( pPlayer )
			filter.AddRecipient( pPlayer );
	}
}

// the players for the sb_extras module, with the rules of sbaudio.Play
int SB_AudioCheckPlayers( lua_State *L, int idx, int *players, int most )
{
	CRecipientFilter filter;
	Recipients( L, idx, filter );
	int count = MIN( filter.GetRecipientCount(), most );
	for ( int i = 0; i < count; i++ )
		players[i] = filter.GetRecipientIndex( i );
	return count;
}

// numbers are shared with sbaudio.Play, so Stop means one sound
int SB_AudioNextId()
{
	s_nSound = s_nSound % 30000 + 1;
	return s_nSound;
}

// returns the number that stops it
static int sbaudio_Play( lua_State *L )
{
	luaL_checktype( L, 1, LUA_TTABLE );
	lua_settop( L, 1 );
	lua_getfield( L, 1, "url" );		// 2
	lua_getfield( L, 1, "players" );	// 3
	lua_getfield( L, 1, "pos" );		// 4
	lua_getfield( L, 1, "entity" );		// 5
	lua_getfield( L, 1, "volume" );		// 6
	lua_getfield( L, 1, "delay" );		// 7

	const char *url = luaL_checkstring( L, 2 );
	luaL_argcheck( L, strlen( url ) < SB_AUDIO_URL_LENGTH &&
		( !V_strnicmp( url, "http://", 7 ) || !V_strnicmp( url, "https://", 8 ) ), 1, "url: http or https, under 190 characters" );
	bool b3D = false;
	Vector pos = vec3_origin;
	if ( !lua_isnil( L, 4 ) )
	{
		pos = luaL_checkvector( L, 4 );
		b3D = true;
	}
	int entity = -1;
	if ( !lua_isnil( L, 5 ) )
	{
		CBaseEntity *pEntity = luaL_checkentity( L, 5 );
		luaL_argcheck( L, pEntity && pEntity->edict(), 1, "entity: not a networked entity" );
		entity = pEntity->entindex();
	}
	float volume = (float)luaL_optnumber( L, 6, 1 );
	volume = volume >= 0 ? MIN( volume, 1.0f ) : 0;
	float delay = (float)luaL_optnumber( L, 7, 1 );
	delay = delay >= 0 ? MIN( delay, 60.0f ) : 0;

	CRecipientFilter filter;
	Recipients( L, 3, filter );
	SB_AudioNextId();
	Send( L, filter, s_nSound, url, gpGlobals->curtime + delay, b3D, pos, entity, volume );
	lua_pushinteger( L, s_nSound );
	return 1;
}

// sbaudio.Stop( id or nil for all, players )
static int sbaudio_Stop( lua_State *L )
{
	lua_settop( L, 2 );
	int id = luaL_optint( L, 1, 0 );
	CRecipientFilter filter;
	Recipients( L, 2, filter );
	// sounds still on their way through the module
	int players[ MAX_PLAYERS ];
	int count = MIN( filter.GetRecipientCount(), MAX_PLAYERS );
	for ( int i = 0; i < count; i++ )
		players[i] = filter.GetRecipientIndex( i );
	SB_ExtrasAudioStop( id, players, count );
	Send( L, filter, id, "", 0, false, vec3_origin, -1, 0 );
	return 0;
}

static const luaL_Reg sbaudiolib[] = {
	{ "Play", sbaudio_Play },
	{ "Stop", sbaudio_Stop },
	{ NULL, NULL }
};

LUALIB_API int luaopen_sbaudio( lua_State *L )
{
	luaL_register( L, "sbaudio", sbaudiolib );
	return 1;
}
