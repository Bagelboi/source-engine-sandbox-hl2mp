//===========================================================================//
//
// Purpose: the interface between the game DLLs and the optional sb_extras
//          module (sb_extras/, built on its own). The game loads
//          <mod>/bin/sb_extras.dll when it is there and works without it.
//
// The module links no Lua and no engine code. Every DLL that links Lua has a
// copy of its own, with its own sentinel objects and allocator, so the module
// calls the copy of the game DLL it serves, through SBLuaApi. A Lua error
// leaves module frames by longjmp: nothing with a destructor may be alive at a
// call that can raise one. Neither side frees what the other allocated.
//
// Change SB_EXTRAS_VERSION with any change to this file.
//
//===========================================================================//

#ifndef SB_EXTRAS_H
#define SB_EXTRAS_H

#ifdef _WIN32
#pragma once
#endif

extern "C" {
#include "lua.h"
#include "lauxlib.h"
}

#define SB_EXTRAS_VERSION	1
#define SB_EXTRAS_EXPORT	"SBExtras_Open"

// X( name ): every Lua function the module calls
#define SB_LUA_FUNCTIONS( X ) \
	X( lua_gettop ) X( lua_settop ) X( lua_pushvalue ) X( lua_type ) X( lua_isnumber ) X( lua_isstring ) \
	X( lua_toboolean ) X( lua_tonumber ) X( lua_tolstring ) X( lua_objlen ) \
	X( lua_pushnil ) X( lua_pushnumber ) X( lua_pushinteger ) X( lua_pushlstring ) X( lua_pushstring ) \
	X( lua_pushboolean ) X( lua_pushcclosure ) X( lua_getfield ) X( lua_setfield ) X( lua_rawgeti ) \
	X( lua_rawseti ) X( lua_createtable ) X( lua_xmove ) \
	X( luaL_checklstring ) X( luaL_optlstring ) X( luaL_checknumber ) X( luaL_optnumber ) \
	X( luaL_checkinteger ) X( luaL_optinteger ) X( luaL_checktype ) X( luaL_argerror ) \
	X( luaL_ref ) X( luaL_unref )

struct SBLuaApi
{
#define SB_LUA_MEMBER( name ) __typeof__( ::name ) *name;
	SB_LUA_FUNCTIONS( SB_LUA_MEMBER )
#undef SB_LUA_MEMBER
};

struct SBSoundParams
{
	bool b3D, bMono, bNoPlay;
	float volume;
	float pos[3];
	int entity;			// -1: none
	float startAt;		// server time, 0: at once
	int serverId;		// 0: made by a script
};

// a playing sound, for its loudness. Valid until the next call into the game
struct SBSoundWindow
{
	const short *samples;	// channels side by side
	int frames, channels, rate;
	double at;				// seconds played
};

struct SBLayer
{
	bool active, looping;
	int sequence;
	float cycle;			// 0 to 1
	float seconds;			// the sequence once through
};

// What the game does for the module. Functions not for this side are NULL.
struct SBExtrasHost
{
	int version;
	int size;				// sizeof( SBExtrasHost )
	bool client;
	SBLuaApi lua;

	int (*PCall)( lua_State *L, int args, int results );	// reports errors
	lua_State *(*State)();									// the main state, or NULL
	double (*Time)();										// real seconds
	float (*CurTime)();
	// a file below sound/ of the game's search paths, handed over in pieces
	void (*Log)( const char *line );
	bool (*ReadFile)( const char *path, void (*sink)( void *ctx, const void *data, unsigned int size ), void *ctx, unsigned int most );

	// server
	int (*MaxPlayers)();
	bool (*HasClient)( int player );						// a person, not a bot
	// nil, a player or a list at idx. Raises for anything else
	int (*CheckPlayers)( lua_State *L, int idx, int *players, int most );
	int (*CheckEntity)( lua_State *L, int idx, unsigned long *handle );	// its index, raises
	int (*EntityIndex)( unsigned long handle );				// -1 when it is gone
	void (*CheckVector)( lua_State *L, int idx, float out[3] );	// raises
	int (*NextSoundId)();
	int (*BlobCreate)( const void *data, unsigned int size );	// 0: refused
	bool (*BlobQueue)( int blob, int player );				// false: too much waiting
	bool (*BlobPending)( int blob );
	void (*BlobCancel)( int blob, int player );
	void (*BlobRelease)( int blob );
	// the layers of an sb_animated, 1 to LayerCount()
	unsigned long (*CheckAnimated)( lua_State *L, int idx );	// raises
	int (*LayerCount)();
	int (*SequenceCount)( unsigned long ent );
	bool (*LayerInfo)( unsigned long ent, int layer, SBLayer *info );	// false: gone
	void (*LayerPlayOnce)( unsigned long ent, int layer, int sequence );	// -1 empties
	void (*LayerWeight)( unsigned long ent, int layer, float weight );

	// client
	bool (*ServerAudioAllowed)();
	// 0, or 2 and why (not a sound) or 3 and why (cannot be kept)
	int (*PlaySound)( const void *data, unsigned int size, const SBSoundParams *params, int *id, const char **error );
	void (*PushSound)( lua_State *L, int id );
	// false when it is not playing. Raises when the value is not a sound
	bool (*SoundWindow)( lua_State *L, int idx, SBSoundWindow *window );
};

// One for each game DLL that loaded the module, all on the main thread
class ISBExtras
{
public:
	virtual void LuaOpen( lua_State *L ) = 0;		// after the game's libraries
	virtual void LuaClose( lua_State *L ) = 0;		// before the state closes
	virtual void Frame() = 0;
	virtual void ServerAudioStop( int soundId, const int *players, int count ) = 0;	// 0: all
	virtual bool WantsData( unsigned int size ) = 0;
	virtual void Data( const void *data, unsigned int size ) = 0;	// from the server
	virtual void Close() = 0;						// frees itself
};

// NULL when the module was built for another version of this file
typedef ISBExtras *(*SBExtrasOpenFn)( int version, const SBExtrasHost *host );

#endif // SB_EXTRAS_H
