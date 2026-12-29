//===========================================================================//
//
// Purpose: sound.PlayURL( url, flags, callback ) on the client, and the sounds
//          a server asks for (sbaudio.Play, game/server/hl2sb/sb_audio_server.cpp).
//
//          The file is downloaded through sb_http, so with all its limits. It
//          is recognised by its header (WAV, or OGG Vorbis through libvorbis),
//          decoded to 16 bit PCM and written as a WAV of our own into
//          hl2sb/cache/sbaudio, which is a search path: the engine plays it
//          like any other sound. Scripts see neither path nor bytes.
//
//          Files are called sb_<hex>.wav, a name made here. Only such files are
//          deleted, one by one, at map change, on quit and at the next start.
//
//===========================================================================//

#ifdef SB_HAVE_VORBIS
#define OV_EXCLUDE_STATIC_CALLBACKS
#include <vorbis/vorbisfile.h>
#endif

#include "cbase.h"
#include <engine/IEngineSound.h>
#include "filesystem.h"
#include "checksum_sha1.h"
#include "usermessages.h"
#include "igamesystem.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "mathlib/lvector.h"
#include "sb_http.h"
#include <string>
#include <vector>

#ifdef _WIN32
#include "winlite.h"
#endif

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

#define SB_AUDIO_MAX_DOWNLOAD	( 32 * 1024 * 1024 )
#define SB_AUDIO_MAX_SECONDS	600
#define SB_AUDIO_MAX_CHANNELS	16
#define SB_AUDIO_MAX_LOADING	4
#define SB_AUDIO_SERVER_PER_10S	6
#define SB_AUDIO_FOLDER			"cache/sbaudio"

static ConVar sb_audio_server( "sb_audio_server", "1", FCVAR_ARCHIVE, "Lets servers play downloaded audio on this computer." );

struct SoundData
{
	int rate;
	int channels;
	std::vector< short > samples;	// channels side by side
	float Length() const { return rate && channels ? (float)( samples.size() / channels ) / rate : 0; }
};

//-----------------------------------------------------------------------------
// Decoding
//-----------------------------------------------------------------------------
static unsigned int Read32( const unsigned char *p ) { return p[0] | ( p[1] << 8 ) | ( p[2] << 16 ) | ( (unsigned int)p[3] << 24 ); }
static unsigned int Read16( const unsigned char *p ) { return p[0] | ( p[1] << 8 ); }

static const char *DecodeWav( const std::string &file, SoundData &out )
{
	const unsigned char *data = (const unsigned char *)file.data();
	size_t size = file.size();
	int bits = 0, format = 0;
	for ( size_t pos = 12; pos + 8 <= size; )
	{
		size_t length = Read32( data + pos + 4 );
		const unsigned char *chunk = data + pos + 8;
		size_t left = size - pos - 8;
		if ( !memcmp( data + pos, "fmt ", 4 ) && length >= 16 && left >= 16 )
		{
			format = Read16( chunk );
			out.channels = Read16( chunk + 2 );
			out.rate = Read32( chunk + 4 );
			bits = Read16( chunk + 14 );
		}
		else if ( !memcmp( data + pos, "data", 4 ) )
		{
			if ( ( format != 1 && format != 0xFFFE ) || ( bits != 8 && bits != 16 ) ||
				 out.channels < 1 || out.channels > 2 || out.rate < 4000 || out.rate > 96000 )
				return "only 8 and 16 bit PCM WAV with one or two channels";
			if ( length > left )
				length = left;
			size_t count = length / ( bits / 8 );
			count -= count % out.channels;
			if ( count / out.channels > (size_t)SB_AUDIO_MAX_SECONDS * out.rate )
				return "the sound is too long";
			out.samples.resize( count );
			for ( size_t i = 0; i < count; i++ )
				out.samples[i] = bits == 16 ? (short)Read16( chunk + i * 2 ) : (short)( ( chunk[i] - 128 ) << 8 );
			return count ? NULL : "an empty sound";
		}
		if ( length > left )
			break;
		pos += 8 + length + ( length & 1 );
	}
	return "a broken WAV file";
}

#ifdef SB_HAVE_VORBIS
struct MemoryFile
{
	const std::string *data;
	size_t pos;
};

static size_t MemoryRead( void *out, size_t size, size_t count, void *source )
{
	MemoryFile *file = (MemoryFile *)source;
	size_t want = MIN( size * count, file->data->size() - file->pos );
	memcpy( out, file->data->data() + file->pos, want );
	file->pos += want;
	return size ? want / size : 0;
}

static int MemorySeek( void *source, ogg_int64_t offset, int whence )
{
	MemoryFile *file = (MemoryFile *)source;
	ogg_int64_t pos = offset + ( whence == SEEK_CUR ? (ogg_int64_t)file->pos : whence == SEEK_END ? (ogg_int64_t)file->data->size() : 0 );
	if ( pos < 0 || pos > (ogg_int64_t)file->data->size() )
		return -1;
	file->pos = (size_t)pos;
	return 0;
}

static long MemoryTell( void *source ) { return (long)( (MemoryFile *)source )->pos; }
#endif

static const char *DecodeOgg( const std::string &file, SoundData &out )
{
#ifdef SB_HAVE_VORBIS
	MemoryFile memory = { &file, 0 };
	ov_callbacks callbacks = { MemoryRead, MemorySeek, NULL, MemoryTell };
	OggVorbis_File vorbis;
	if ( ov_open_callbacks( &memory, &vorbis, NULL, 0, callbacks ) != 0 )
		return "a broken OGG file, or not Vorbis";

	const char *error = NULL;
	vorbis_info *info = ov_info( &vorbis, -1 );
	out.channels = info ? info->channels : 0;
	out.rate = info ? (int)info->rate : 0;
	if ( out.channels < 1 || out.channels > 2 || out.rate < 4000 || out.rate > 96000 )
		error = "only OGG with one or two channels";
	size_t limit = error ? 0 : (size_t)SB_AUDIO_MAX_SECONDS * out.rate * out.channels;
	while ( !error )
	{
		char buffer[4096];
		int section = 0;
		long got = ov_read( &vorbis, buffer, sizeof( buffer ), 0, 2, 1, &section );
		if ( got == 0 )
			break;
		if ( got == OV_HOLE )
			continue;
		// a later part may have another format
		vorbis_info *now = got > 0 ? ov_info( &vorbis, section ) : NULL;
		if ( !now || now->channels != out.channels || now->rate != out.rate )
			error = "a broken OGG file";
		else if ( out.samples.size() + got / 2 > limit )
			error = "the sound is too long";
		else
			out.samples.insert( out.samples.end(), (short *)buffer, (short *)( buffer + got ) );
	}
	ov_clear( &vorbis );
	if ( !error && out.samples.empty() )
		error = "an empty sound";
	return error;
#else
	return "this build has no OGG decoder (libvorbis)";
#endif
}

// the header decides, not the name or what the server said it is
static const char *Decode( const std::string &file, SoundData &out )
{
	if ( file.size() > 44 && !memcmp( file.data(), "RIFF", 4 ) && !memcmp( file.data() + 8, "WAVE", 4 ) )
		return DecodeWav( file, out );
	if ( file.size() > 27 && !memcmp( file.data(), "OggS", 4 ) )
		return DecodeOgg( file, out );
	return "not a WAV or OGG file";
}

// the engine mixes 11025, 22050 and 44100 Hz
static void Convert( SoundData &sound, bool bMono )
{
	int channels = bMono ? 1 : sound.channels;
	int rate = ( sound.rate == 11025 || sound.rate == 22050 || sound.rate == 44100 ) ? sound.rate : 44100;
	if ( channels == sound.channels && rate == sound.rate )
		return;
	size_t frames = sound.samples.size() / sound.channels;
	size_t count = (size_t)( (double)frames * rate / sound.rate );
	std::vector< short > out( count * channels );
	for ( size_t i = 0; i < count; i++ )
	{
		double at = (double)i * sound.rate / rate;
		size_t a = (size_t)at, b = MIN( a + 1, frames - 1 );
		double part = at - a;
		for ( int c = 0; c < channels; c++ )
		{
			double value = 0;
			int from = channels == sound.channels ? c : 0, to = channels == sound.channels ? c + 1 : sound.channels;
			for ( int s = from; s < to; s++ )
				value += sound.samples[a * sound.channels + s] * ( 1 - part ) + sound.samples[b * sound.channels + s] * part;
			out[i * channels + c] = (short)( value / ( to - from ) );
		}
	}
	sound.samples.swap( out );
	sound.channels = channels;
	sound.rate = rate;
}

//-----------------------------------------------------------------------------
// The files
//-----------------------------------------------------------------------------
static char s_Root[MAX_PATH];		// <mod>/cache/sbaudio, empty when unusable

// a junction or link could lead the deleting somewhere else
static bool PlainFolder( const char *path )
{
#ifdef _WIN32
	DWORD attributes = GetFileAttributesA( path );
	return attributes != INVALID_FILE_ATTRIBUTES && ( attributes & FILE_ATTRIBUTE_DIRECTORY ) && !( attributes & FILE_ATTRIBUTE_REPARSE_POINT );
#else
	return false;
#endif
}

static bool MakeFolder( char *path, const char *name )
{
	V_AppendSlash( path, MAX_PATH );
	V_strncat( path, name, MAX_PATH );
#ifdef _WIN32
	CreateDirectoryA( path, NULL );
#endif
	return PlainFolder( path );
}

static bool OurName( const char *name )
{
	if ( V_strncmp( name, "sb_", 3 ) )
		return false;
	const char *p = name + 3;
	while ( V_isxdigit( *p ) || *p == '_' )
		p++;
	return p > name + 3 && !V_strcmp( p, ".wav" );
}

// every file of ours in the folder, or one
static void DeleteFiles()
{
#ifdef _WIN32
	char folder[MAX_PATH], pattern[MAX_PATH];
	V_snprintf( folder, sizeof( folder ), "%s\\sound\\sbaudio", s_Root );
	if ( !s_Root[0] || !PlainFolder( folder ) )
		return;
	V_snprintf( pattern, sizeof( pattern ), "%s\\sb_*.wav", folder );
	WIN32_FIND_DATAA found;
	HANDLE search = FindFirstFileA( pattern, &found );
	if ( search == INVALID_HANDLE_VALUE )
		return;
	do
	{
		if ( ( found.dwFileAttributes & ( FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT ) ) || !OurName( found.cFileName ) )
			continue;
		char file[MAX_PATH];
		V_snprintf( file, sizeof( file ), "%s\\%s", folder, found.cFileName );
		// one still held open stays for the next time
		DeleteFileA( file );
	} while ( FindNextFileA( search, &found ) );
	FindClose( search );
#endif
}

static void SetUpFolder()
{
	static bool s_bDone = false;
	if ( s_bDone )
		return;
	s_bDone = true;
	char path[MAX_PATH], sounds[MAX_PATH];
	V_strncpy( path, engine->GetGameDirectory(), sizeof( path ) );
	if ( !MakeFolder( path, "cache" ) || !MakeFolder( path, "sbaudio" ) )
		return;
	V_strncpy( sounds, path, sizeof( sounds ) );
	if ( !MakeFolder( sounds, "sound" ) || !MakeFolder( sounds, "sbaudio" ) )
		return;
	V_strncpy( s_Root, path, sizeof( s_Root ) );
	// leftovers of a game that did not end cleanly
	DeleteFiles();
	filesystem->AddSearchPath( s_Root, "GAME", PATH_ADD_TO_TAIL );
}

// writes the sound from a time on; name is what the engine is asked to play
static bool WriteWave( const SoundData &sound, const char *id, float from, char *name, int nameSize )
{
	SetUpFolder();
	if ( !s_Root[0] )
		return false;
	size_t first = (size_t)( MAX( from, 0.0f ) * sound.rate ) * sound.channels;
	if ( first >= sound.samples.size() )
		return false;
	char file[MAX_PATH];
	V_snprintf( name, nameSize, "sbaudio/sb_%s_%x.wav", id, (unsigned int)( MAX( from, 0.0f ) * 100 ) );
	V_snprintf( file, sizeof( file ), "%s/sound/%s", s_Root, name );
	V_FixSlashes( file );

	unsigned int bytes = (unsigned int)( ( sound.samples.size() - first ) * 2 );
	unsigned char header[44];
	memcpy( header, "RIFF....WAVEfmt ....................data....", 44 );
	struct Put
	{
		static void Bytes( unsigned char *at, unsigned int value, int count )
		{
			for ( int i = 0; i < count; i++ )
				at[i] = (unsigned char)( value >> ( i * 8 ) );
		}
	};
	Put::Bytes( header + 4, bytes + 36, 4 );
	Put::Bytes( header + 16, 16, 4 );
	Put::Bytes( header + 20, 1, 2 );
	Put::Bytes( header + 22, sound.channels, 2 );
	Put::Bytes( header + 24, sound.rate, 4 );
	Put::Bytes( header + 28, sound.rate * sound.channels * 2, 4 );
	Put::Bytes( header + 32, sound.channels * 2, 2 );
	Put::Bytes( header + 34, 16, 2 );
	Put::Bytes( header + 40, bytes, 4 );

	FILE *out = fopen( file, "rb" );
	if ( out )
	{
		// the same sound was written before
		fclose( out );
		return true;
	}
	out = fopen( file, "wb" );
	if ( !out )
		return false;
	bool ok = fwrite( header, 1, sizeof( header ), out ) == sizeof( header ) &&
			  fwrite( &sound.samples[first], 1, bytes, out ) == bytes;
	fclose( out );
	return ok;
}

//-----------------------------------------------------------------------------
// Sounds that are loaded
//-----------------------------------------------------------------------------
struct Channel
{
	int id;
	SoundData sound;
	char hash[41];
	char name[MAX_PATH];
	bool b3D;
	float volume;
	Vector pos;
	int entity;			// -1: none
	int guid;			// 0: not playing
	float started;		// gpGlobals->realtime when position 0 would have been
	float paused;		// where Play goes on
	float startAt;		// server time a waiting sound starts at, 0: none
	int serverId;		// 0: made by a script
};

static CUtlVector< Channel * > s_Channels;
static int s_nNextId = 1;
static int s_nLoading;
static int s_nGeneration;		// downloads of an earlier level are ignored

static Channel *Find( int id )
{
	FOR_EACH_VEC( s_Channels, i )
	{
		if ( s_Channels[i]->id == id )
			return s_Channels[i];
	}
	return NULL;
}

static bool Playing( Channel *p )
{
	if ( p->guid && !enginesound->IsSoundStillPlaying( p->guid ) && gpGlobals->realtime - p->started > 0.3f )
	{
		p->guid = 0;
		p->paused = 0;
	}
	return p->guid != 0;
}

static float Time( Channel *p )
{
	return Playing( p ) ? clamp( gpGlobals->realtime - p->started, 0.0f, p->sound.Length() ) : p->paused;
}

static void StopSound( Channel *p )
{
	if ( p->guid )
		enginesound->StopSoundByGuid( p->guid );
	p->guid = 0;
}

static bool Play( Channel *p, float from )
{
	StopSound( p );
	if ( from >= p->sound.Length() || !WriteWave( p->sound, p->hash, from, p->name, sizeof( p->name ) ) )
		return false;

	CLocalPlayerFilter filter;
	EmitSound_t params;
	params.m_pSoundName = p->name;
	params.m_flVolume = p->volume;
	params.m_nChannel = CHAN_STATIC;
	int entity = SOUND_FROM_LOCAL_PLAYER;
	Vector origin = p->pos;
	if ( p->entity >= 0 )
	{
		// on an entity it is its voice
		params.m_nChannel = CHAN_VOICE;
		params.m_SoundLevel = SNDLVL_80dB;
		entity = p->entity;
	}
	else if ( p->b3D )
	{
		params.m_SoundLevel = SNDLVL_80dB;
		entity = SOUND_FROM_WORLD;
		params.m_pOrigin = &origin;
	}
	enginesound->PrecacheSound( p->name );
	C_BaseEntity::EmitSound( filter, entity, params );
	p->guid = enginesound->GetGuidForLastSoundEmitted();
	p->started = gpGlobals->realtime - from;
	p->paused = from;
	return p->guid != 0;
}

static void Release( int i )
{
	StopSound( s_Channels[i] );
	delete s_Channels[i];
	s_Channels.Remove( i );
}

// room for one more, taking the oldest that has finished
static bool MakeRoom()
{
	for ( int i = 0; i < s_Channels.Count() && s_Channels.Count() >= SB_AUDIO_MAX_CHANNELS; i++ )
	{
		if ( !Playing( s_Channels[i] ) && !s_Channels[i]->startAt && s_Channels[i]->paused == 0 )
			Release( i-- );
	}
	return s_Channels.Count() < SB_AUDIO_MAX_CHANNELS;
}

//-----------------------------------------------------------------------------
// Downloading
//-----------------------------------------------------------------------------
struct Pending
{
	int generation;
	int callback;		// Lua reference, LUA_NOREF for the server's
	bool b3D, bMono, bNoPlay;
	float volume;
	Vector pos;
	int entity;
	float startAt;
	int serverId;
};

static void PushChannel( lua_State *L, int id );

static void Answer( Pending *p, int id, int errorId, const char *error )
{
	if ( L && p->callback != LUA_NOREF && p->generation == s_nGeneration )
	{
		lua_rawgeti( L, LUA_REGISTRYINDEX, p->callback );
		luaL_unref( L, LUA_REGISTRYINDEX, p->callback );
		if ( id )
		{
			PushChannel( L, id );
			luasrc_pcall( L, 1, 0, 0 );
		}
		else
		{
			lua_pushnil( L );
			lua_pushinteger( L, errorId );
			lua_pushstring( L, error );
			luasrc_pcall( L, 3, 0, 0 );
		}
	}
	else if ( !id )
		Warning( "sound: %s\n", error );
}

static void Drop( void *pContext )
{
	s_nLoading--;
	delete (Pending *)pContext;
}

static void Done( const SBHttpResult &result, void *pContext )
{
	Pending *p = (Pending *)pContext;
	SoundData sound;
	const char *error = NULL;
	if ( p->generation != s_nGeneration )
		error = "the level changed";
	else if ( !result.ok )
		error = result.error.c_str();
	else if ( result.code != 200 )
		error = "the server did not send the file";
	else
		error = Decode( result.body, sound );

	if ( error )
		Answer( p, 0, result.ok ? 2 : 1, error );
	else if ( !MakeRoom() )
		Answer( p, 0, 3, "too many sounds" );
	else
	{
		Convert( sound, p->bMono || p->b3D || p->entity >= 0 );
		Channel *channel = new Channel;
		channel->id = s_nNextId++;
		channel->sound.rate = sound.rate;
		channel->sound.channels = sound.channels;
		channel->sound.samples.swap( sound.samples );
		CSHA1 sha;
		sha.Update( (unsigned char *)result.body.data(), result.body.size() );
		sha.Final();
		unsigned char hash[20];
		sha.GetHash( hash );
		for ( int i = 0; i < 16; i++ )
			V_snprintf( channel->hash + i * 2, 3, "%02x", hash[i] );
		V_strncat( channel->hash, channel->sound.channels == 1 ? "1" : "2", sizeof( channel->hash ) );
		channel->name[0] = 0;
		channel->b3D = p->b3D;
		channel->volume = p->volume;
		channel->pos = p->pos;
		channel->entity = p->entity;
		channel->guid = 0;
		channel->started = channel->paused = 0;
		channel->startAt = p->startAt;
		channel->serverId = p->serverId;
		s_Channels.AddToTail( channel );
		int id = channel->id;
		if ( !p->bNoPlay && !p->startAt && !Play( channel, 0 ) )
			Warning( "sound: could not play\n" );
		Answer( p, id, 0, NULL );
	}
	s_nLoading--;
	delete p;
}

static bool Load( const char *url, Pending *p, std::string &error )
{
	if ( s_nLoading >= SB_AUDIO_MAX_LOADING )
		error = "too many sounds are loading";
	else if ( strlen( url ) > 2000 || ( V_strnicmp( url, "http://", 7 ) && V_strnicmp( url, "https://", 8 ) ) )
		error = "only http and https addresses";
	else
	{
		for ( const char *c = url; *c && error.empty(); c++ )
		{
			if ( (unsigned char)*c <= 32 || *c == 127 )
				error = "the url has characters that are not allowed";
		}
	}
	if ( error.empty() )
	{
		SBHttpRequest request;
		request.method = "GET";
		request.url = url;
		request.maxBytes = SB_AUDIO_MAX_DOWNLOAD;
		request.timeoutSeconds = 120;
		if ( SB_HttpQueue( request, Done, Drop, p, error ) )
		{
			s_nLoading++;
			return true;
		}
	}
	return false;
}

//-----------------------------------------------------------------------------
// Lua
//-----------------------------------------------------------------------------
#define CHANNEL_META "SBAudioChannel"

static void PushChannel( lua_State *L, int id )
{
	*(int *)lua_newuserdata( L, sizeof( int ) ) = id;
	luaL_getmetatable( L, CHANNEL_META );
	lua_setmetatable( L, -2 );
}

static Channel *CheckChannel( lua_State *L )
{
	Channel *p = Find( *(int *)luaL_checkudata( L, 1, CHANNEL_META ) );
	if ( !p )
		luaL_error( L, "the sound is gone" );
	return p;
}

static int channel_IsValid( lua_State *L )
{
	lua_pushboolean( L, Find( *(int *)luaL_checkudata( L, 1, CHANNEL_META ) ) != NULL );
	return 1;
}

static int channel_Play( lua_State *L )
{
	Channel *p = CheckChannel( L );
	if ( !Playing( p ) )
		Play( p, p->paused < p->sound.Length() ? p->paused : 0 );
	return 0;
}

static int channel_Pause( lua_State *L )
{
	Channel *p = CheckChannel( L );
	p->paused = Time( p );
	StopSound( p );
	return 0;
}

// stops and frees: the channel is not valid afterwards, as in Garry's Mod
static int channel_Stop( lua_State *L )
{
	int id = CheckChannel( L )->id;
	FOR_EACH_VEC( s_Channels, i )
	{
		if ( s_Channels[i]->id == id )
		{
			Release( i );
			break;
		}
	}
	return 0;
}

static int channel_SetVolume( lua_State *L )
{
	Channel *p = CheckChannel( L );
	float volume = (float)luaL_checknumber( L, 2 );
	p->volume = volume >= 0 ? MIN( volume, 1.0f ) : 0;
	if ( Playing( p ) )
		enginesound->SetVolumeByGuid( p->guid, p->volume );
	return 0;
}

static int channel_GetVolume( lua_State *L )
{
	lua_pushnumber( L, CheckChannel( L )->volume );
	return 1;
}

static int channel_SetPos( lua_State *L )
{
	Channel *p = CheckChannel( L );
	Vector pos = luaL_checkvector( L, 2 );
	bool moved = pos.DistToSqr( p->pos ) > 1;
	p->pos = pos;
	// a sound in the world cannot be moved: it goes on from the new place
	if ( moved && p->b3D && p->entity < 0 && Playing( p ) )
		Play( p, Time( p ) );
	return 0;
}

static int channel_SetTime( lua_State *L )
{
	Channel *p = CheckChannel( L );
	float time = (float)luaL_checknumber( L, 2 );
	time = time >= 0 ? MIN( time, p->sound.Length() ) : 0;
	if ( Playing( p ) )
		Play( p, time );
	else
		p->paused = time;
	return 0;
}

static int channel_GetTime( lua_State *L ) { lua_pushnumber( L, Time( CheckChannel( L ) ) ); return 1; }
static int channel_GetLength( lua_State *L ) { lua_pushnumber( L, CheckChannel( L )->sound.Length() ); return 1; }
// 0 stopped, 1 playing, 2 paused, as GetState of Garry's Mod
static int channel_GetState( lua_State *L )
{
	Channel *p = CheckChannel( L );
	lua_pushinteger( L, Playing( p ) ? 1 : ( p->paused > 0 ? 2 : 0 ) );
	return 1;
}

static int sound_PlayURL( lua_State *L_ )
{
	const char *url = luaL_checkstring( L_, 1 );
	const char *flags = luaL_optstring( L_, 2, "" );
	luaL_checktype( L_, 3, LUA_TFUNCTION );

	Pending *p = new Pending;
	p->generation = s_nGeneration;
	p->b3D = strstr( flags, "3d" ) != NULL;
	p->bMono = strstr( flags, "mono" ) != NULL;
	p->bNoPlay = strstr( flags, "noplay" ) != NULL;
	p->volume = 1;
	p->pos = vec3_origin;
	p->entity = -1;
	p->startAt = 0;
	p->serverId = 0;
	lua_settop( L_, 3 );
	if ( L_ != L )
		lua_xmove( L_, L, 1 );
	p->callback = luaL_ref( L, LUA_REGISTRYINDEX );

	std::string error;
	if ( !Load( url, p, error ) )
	{
		Answer( p, 0, 1, error.c_str() );
		delete p;
	}
	return 0;
}

static const luaL_Reg soundlib[] = {
	{ "PlayURL", sound_PlayURL },
	{ NULL, NULL }
};

#define M(name) { #name, channel_##name }
static const luaL_Reg channelmethods[] = {
	M(IsValid), M(Play), M(Pause), M(Stop), M(SetVolume), M(GetVolume), M(SetPos), M(SetTime),
	M(GetTime), M(GetLength), M(GetState),
	{ NULL, NULL }
};
#undef M

LUALIB_API int luaopen_sbaudio_client( lua_State *L_ )
{
	luaL_newmetatable( L_, CHANNEL_META );
	lua_pushvalue( L_, -1 );
	lua_setfield( L_, -2, "__index" );
	luaL_register( L_, NULL, channelmethods );
	lua_pop( L_, 1 );
	luaL_register( L_, "sound", soundlib );
	return 1;
}

//-----------------------------------------------------------------------------
// The server's requests and the level
//-----------------------------------------------------------------------------
static void MsgFunc_SBAudio( bf_read &msg )
{
	int id = msg.ReadShort();
	char url[200];
	msg.ReadString( url, sizeof( url ) );
	if ( !url[0] )
	{
		// stop
		for ( int i = s_Channels.Count() - 1; i >= 0; i-- )
		{
			if ( s_Channels[i]->serverId && ( !id || s_Channels[i]->serverId == id ) )
				Release( i );
		}
		return;
	}
	float startAt = msg.ReadFloat();
	bool b3D = msg.ReadByte() != 0;
	Vector pos;
	msg.ReadBitVec3Coord( pos );
	int entity = msg.ReadShort();
	if ( entity < 0 || entity >= MAX_EDICTS )
		entity = -1;
	float volume = msg.ReadByte() / 255.0f;
	if ( !sb_audio_server.GetBool() )
		return;

	// a server cannot keep this computer downloading
	static float s_flTimes[SB_AUDIO_SERVER_PER_10S];
	static int s_iNext;
	if ( s_flTimes[s_iNext] && gpGlobals->realtime - s_flTimes[s_iNext] >= 0 && gpGlobals->realtime - s_flTimes[s_iNext] < 10 )
	{
		Warning( "sound: the server asks for too many sounds\n" );
		return;
	}
	s_flTimes[s_iNext] = gpGlobals->realtime;
	s_iNext = ( s_iNext + 1 ) % SB_AUDIO_SERVER_PER_10S;

	Pending *p = new Pending;
	p->generation = s_nGeneration;
	p->callback = LUA_NOREF;
	p->b3D = b3D;
	p->bMono = false;
	p->bNoPlay = false;
	p->volume = volume;
	p->pos = pos;
	p->entity = entity;
	p->startAt = startAt;
	p->serverId = id;
	std::string error;
	if ( !Load( url, p, error ) )
	{
		Warning( "sound: %s\n", error.c_str() );
		delete p;
	}
}

class CSBAudioSystem : public CAutoGameSystemPerFrame
{
public:
	CSBAudioSystem() : CAutoGameSystemPerFrame( "CSBAudioSystem" ), m_bHooked( false ) {}

	virtual void LevelInitPreEntity()
	{
		SetUpFolder();
		if ( !m_bHooked )
		{
			usermessages->HookMessage( "SBAudio", MsgFunc_SBAudio );
			m_bHooked = true;
		}
	}

	virtual void Update( float frametime )
	{
		FOR_EACH_VEC( s_Channels, i )
		{
			Channel *p = s_Channels[i];
			if ( !p->startAt || gpGlobals->curtime < p->startAt )
				continue;
			// late: joins at the right place, or not at all
			float late = gpGlobals->curtime - p->startAt;
			p->startAt = 0;
			bool ok = late < p->sound.Length() && Play( p, late < 0.25f ? 0 : late );
			// seen with developer 1
			DevMsg( "sound: server sound %d, %.2f s late, %s\n", p->serverId, late, ok ? "playing" : "skipped" );
		}
	}

	virtual void LevelShutdownPostEntity() { Clear(); }
	virtual void Shutdown() { Clear(); }

private:
	void Clear()
	{
		s_nGeneration++;
		while ( s_Channels.Count() )
			Release( s_Channels.Count() - 1 );
		DeleteFiles();
	}

	bool m_bHooked;
};
static CSBAudioSystem s_SBAudioSystem;
