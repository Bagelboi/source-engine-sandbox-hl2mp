//===========================================================================//
//
// Purpose: loads the optional sb_extras module from the mod's own bin folder,
//          by that one name, and is its view of the game. See sb_extras.h.
//
//===========================================================================//

#include "cbase.h"
#include "filesystem.h"
#include "igamesystem.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "sb_extras_core.h"
#include "sb_net.h"
#ifndef CLIENT_DLL
#include "lbaseentity_shared.h"
#include "lbaseplayer_shared.h"
#include "mathlib/lvector.h"
#endif

#ifdef _WIN32
#include "winlite.h"
#define SB_EXTRAS_FILE	"sb_extras.dll"
#else
#include <dlfcn.h>
#define SB_EXTRAS_FILE	"sb_extras.so"
#endif

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

static ISBExtras *s_pExtras;
static void *s_hLibrary;
static SBExtrasHost s_Host;

static lua_State *HostState() { return L; }
static int HostPCall( lua_State *L_, int args, int results ) { return luasrc_pcall( L_, args, results, 0 ); }
static double HostTime() { return Plat_FloatTime(); }
static float HostCurTime() { return gpGlobals->curtime; }
static void HostLog( const char *line ) { Warning( "%s\n", line ); }

static bool HostReadFile( const char *path, void (*sink)( void *, const void *, unsigned int ), void *ctx, unsigned int most )
{
	FileHandle_t file = filesystem->Open( path, "rb", "GAME" );
	if ( !file )
		return false;
	unsigned int size = filesystem->Size( file );
	bool ok = size <= most;
	char buffer[16384];
	while ( ok && size )
	{
		int want = (int)MIN( size, (unsigned int)sizeof( buffer ) );
		ok = filesystem->Read( buffer, want, file ) == want;
		if ( ok )
			sink( ctx, buffer, want );
		size -= want;
	}
	filesystem->Close( file );
	return ok;
}

#ifndef CLIENT_DLL
static int HostMaxPlayers() { return gpGlobals->maxClients; }

static bool HostHasClient( int player )
{
	CBasePlayer *pPlayer = player >= 1 && player <= gpGlobals->maxClients ? UTIL_PlayerByIndex( player ) : NULL;
	return pPlayer && pPlayer->IsConnected() && !pPlayer->IsFakeClient();
}

static int HostCheckEntity( lua_State *L_, int idx, unsigned long *handle )
{
	CBaseEntity *pEntity = luaL_checkentity( L_, idx );
	luaL_argcheck( L_, pEntity->edict() != NULL, idx, "not a networked entity" );
	*handle = pEntity->GetRefEHandle().ToInt();
	return pEntity->entindex();
}

static void HostCheckVector( lua_State *L_, int idx, float out[3] )
{
	Vector v = luaL_checkvector( L_, idx );
	for ( int i = 0; i < 3; i++ )
		out[i] = v[i];
}

static int HostEntityIndex( unsigned long handle )
{
	CBaseEntity *pEntity = gEntList.GetBaseEntity( CBaseHandle( handle ) );
	return pEntity && pEntity->edict() ? pEntity->entindex() : -1;
}
#endif

static void FillHost()
{
	s_Host.version = SB_EXTRAS_VERSION;
	s_Host.size = sizeof( s_Host );
#define SB_LUA_FILL( name ) s_Host.lua.name = &::name;
	SB_LUA_FUNCTIONS( SB_LUA_FILL )
#undef SB_LUA_FILL
	s_Host.PCall = HostPCall;
	s_Host.State = HostState;
	s_Host.Time = HostTime;
	s_Host.CurTime = HostCurTime;
	s_Host.Log = HostLog;
	s_Host.ReadFile = HostReadFile;
#ifdef CLIENT_DLL
	s_Host.client = true;
	s_Host.ServerAudioAllowed = SB_AudioServerAllowed;
	s_Host.PlaySound = SB_AudioPlayBytes;
	s_Host.PushSound = SB_AudioPushChannel;
	s_Host.SoundWindow = SB_AudioWindow;
#else
	s_Host.client = false;
	s_Host.MaxPlayers = HostMaxPlayers;
	s_Host.HasClient = HostHasClient;
	s_Host.CheckPlayers = SB_AudioCheckPlayers;
	s_Host.CheckEntity = HostCheckEntity;
	s_Host.EntityIndex = HostEntityIndex;
	s_Host.CheckVector = HostCheckVector;
	s_Host.NextSoundId = SB_AudioNextId;
	s_Host.BlobCreate = SB_NetBlobCreate;
	s_Host.BlobQueue = SB_NetBlobQueue;
	s_Host.BlobPending = SB_NetBlobPending;
	s_Host.BlobCancel = SB_NetBlobCancel;
	s_Host.BlobRelease = SB_NetBlobRelease;
	s_Host.CheckAnimated = SB_AnimatedCheck;
	s_Host.LayerCount = SB_AnimatedLayerCount;
	s_Host.SequenceCount = SB_AnimatedSequenceCount;
	s_Host.LayerInfo = SB_AnimatedLayerInfo;
	s_Host.LayerPlayOnce = SB_AnimatedLayerPlayOnce;
	s_Host.LayerWeight = SB_AnimatedLayerWeight;
#endif
}

// the listen server has both game DLLs in one process: say it once
static void SayOnce( const char *pWhy )
{
#ifdef _WIN32
	char said[2];
	if ( GetEnvironmentVariableA( "SB_EXTRAS_SAID", said, sizeof( said ) ) )
		return;
	SetEnvironmentVariableA( "SB_EXTRAS_SAID", "1" );
#endif
	Warning( SB_EXTRAS_FILE " is not used: %s\n", pWhy );
}

static void Unload()
{
	if ( s_pExtras )
	{
		s_pExtras->Close();
		s_pExtras = NULL;
	}
	if ( s_hLibrary )
	{
#ifdef _WIN32
		FreeLibrary( (HMODULE)s_hLibrary );
#else
		dlclose( s_hLibrary );
#endif
		s_hLibrary = NULL;
	}
}

static void Load()
{
	static bool s_bTried = false;
	if ( s_bTried )
		return;
	s_bTried = true;

	char path[MAX_PATH];
#ifdef CLIENT_DLL
	V_strncpy( path, engine->GetGameDirectory(), sizeof( path ) );
#else
	engine->GetGameDir( path, sizeof( path ) );
#endif
	// only the mod's own file, never something on the DLL search path
	if ( !V_IsAbsolutePath( path ) )
		return;
	V_AppendSlash( path, sizeof( path ) );
	V_strncat( path, "bin/" SB_EXTRAS_FILE, sizeof( path ) );
	V_FixSlashes( path );

	SBExtrasOpenFn open = NULL;
#ifdef _WIN32
	if ( GetFileAttributesA( path ) == INVALID_FILE_ATTRIBUTES )
		return;			// not installed, which is fine
	s_hLibrary = LoadLibraryA( path );
	if ( s_hLibrary )
		open = (SBExtrasOpenFn)GetProcAddress( (HMODULE)s_hLibrary, SB_EXTRAS_EXPORT );
#else
	FILE *present = fopen( path, "rb" );
	if ( !present )
		return;
	fclose( present );
	s_hLibrary = dlopen( path, RTLD_NOW | RTLD_LOCAL );
	if ( s_hLibrary )
		open = (SBExtrasOpenFn)dlsym( s_hLibrary, SB_EXTRAS_EXPORT );
#endif
	if ( open )
	{
		FillHost();
		s_pExtras = open( SB_EXTRAS_VERSION, &s_Host );
	}
	if ( !s_pExtras )
	{
		SayOnce( !s_hLibrary ? "it could not be loaded" : "it is not for this version of the game" );
		Unload();
	}
}

void SB_ExtrasLuaOpen( lua_State *L_ )
{
	Load();
	if ( s_pExtras )
		s_pExtras->LuaOpen( L_ );
}

void SB_ExtrasLuaClose( lua_State *L_ )
{
	if ( s_pExtras )
		s_pExtras->LuaClose( L_ );
}

#ifdef CLIENT_DLL
bool SB_ExtrasWantsData( unsigned int size )
{
	return s_pExtras && s_pExtras->WantsData( size );
}

void SB_ExtrasData( const void *data, unsigned int size )
{
	if ( s_pExtras )
		s_pExtras->Data( data, size );
}
#else
void SB_ExtrasAudioStop( int soundId, const int *players, int count )
{
	if ( s_pExtras )
		s_pExtras->ServerAudioStop( soundId, players, count );
}
#endif

class CSBExtrasSystem : public CAutoGameSystemPerFrame
{
public:
	CSBExtrasSystem() : CAutoGameSystemPerFrame( "CSBExtrasSystem" ) {}
#ifdef CLIENT_DLL
	virtual void Update( float frametime ) { if ( s_pExtras ) s_pExtras->Frame(); }
#else
	virtual void FrameUpdatePostEntityThink() { if ( s_pExtras ) s_pExtras->Frame(); }
#endif
	// the Lua state is gone by now, see luasrc_shutdown
	virtual void Shutdown() { Unload(); }
};
static CSBExtrasSystem s_SBExtrasSystem;
