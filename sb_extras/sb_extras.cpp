//===========================================================================//
//
// Purpose: the sb_extras module, see game/shared/sb_extras.h. It adds, when the
//          game finds it in <mod>/bin:
//
//   sbaudio.PlayData{ data =, players =, pos =, entity =, volume =, delay = }  server
//   sound.PlayData( data, flags, callback )                                    client
//   sbaudio.Envelope( data or "sound/...", stepsPerSecond )                    both
//   channel:GetLevel()                                                         client
//   sbtts.Speak{ text =, voice =, rate =, entity =, steps =, done = }, Voices  server
//   sbmic.Start(), Stop(), IsRecording(), Available()                         client
//   sbox.PlayGesture( ent, sequence, weight, blendIn, blendOut )               server
//
// The Lua functions check their arguments before they make anything with a
// destructor, as an error leaves them by longjmp.
//
//===========================================================================//

#include <math.h>
#include <stdio.h>
#include <string.h>
#include <deque>
#include <string>
#include <vector>

#include "sb_extras.h"
#include "sb_decode.h"
#include "speech.h"
#include "mic.h"

// Every Lua call goes to the copy of the game DLL being served, which each
// function names LUA. No Lua is linked, so a missed one does not link.
#define lua_gettop			LUA->lua_gettop
#define lua_settop			LUA->lua_settop
#define lua_pushvalue		LUA->lua_pushvalue
#define lua_type			LUA->lua_type
#define lua_isnumber		LUA->lua_isnumber
#define lua_isstring		LUA->lua_isstring
#define lua_toboolean		LUA->lua_toboolean
#define lua_tonumber		LUA->lua_tonumber
#define lua_tolstring		LUA->lua_tolstring
#define lua_objlen			LUA->lua_objlen
#define lua_pushnil			LUA->lua_pushnil
#define lua_pushnumber		LUA->lua_pushnumber
#define lua_pushinteger		LUA->lua_pushinteger
#define lua_pushlstring		LUA->lua_pushlstring
#define lua_pushstring		LUA->lua_pushstring
#define lua_pushboolean		LUA->lua_pushboolean
#define lua_pushcclosure	LUA->lua_pushcclosure
#define lua_getfield		LUA->lua_getfield
#define lua_setfield		LUA->lua_setfield
#define lua_rawgeti			LUA->lua_rawgeti
#define lua_rawseti			LUA->lua_rawseti
#define lua_createtable		LUA->lua_createtable
#define lua_xmove			LUA->lua_xmove
#define luaL_checklstring	LUA->luaL_checklstring
#define luaL_optlstring		LUA->luaL_optlstring
#define luaL_checknumber	LUA->luaL_checknumber
#define luaL_optnumber		LUA->luaL_optnumber
#define luaL_checkinteger	LUA->luaL_checkinteger
#define luaL_optinteger		LUA->luaL_optinteger
#define luaL_checktype		LUA->luaL_checktype
#define luaL_argerror		LUA->luaL_argerror
#define luaL_ref			LUA->luaL_ref
#define luaL_unref			LUA->luaL_unref

#define MAX_CLIENTS			128
#define SOUNDS_PER_10S		6
#define META_BYTES			22
#define SPEECH_MAX_TEXT		1000
#define SPEECH_MAX_WAITING	8
#define SPEECH_SEND_WAIT	60.0

//-----------------------------------------------------------------------------
// So many in any ten seconds
//-----------------------------------------------------------------------------
struct Rate
{
	Rate() : next( 0 ) { memset( times, 0, sizeof( times ) ); }
	bool Take( double now )
	{
		if ( times[next] && now - times[next] < 10 )
			return false;
		times[next] = now;
		next = ( next + 1 ) % SOUNDS_PER_10S;
		return true;
	}
	double times[SOUNDS_PER_10S];
	int next;
};

// a sound on its way to the clients
struct Record
{
	int blob, soundId;
};

struct Spoken
{
	std::string text, voice;
	int rate, steps, done;			// done: Lua reference
	int entity;						// index, -1: none
	unsigned long handle;
	int soundId;					// known from the start, for sbaudio.Stop
	SpeechJob *job;
	// after the voice was made
	int blob;
	double since;
	float seconds;
	std::vector< float > levels;
};

struct Gesture
{
	unsigned long ent;
	int layer, sequence;
	float weight, blendIn, blendOut;
};

struct SoundMeta
{
	int soundId, entity;
	float startAt, volume;
	bool b3D;
	float pos[3];
};

class Side : public ISBExtras
{
public:
	Side( const SBExtrasHost *pHost ) : host( pHost ) {}
	virtual ~Side() {}

	virtual void LuaOpen( lua_State *L );
	virtual void LuaClose( lua_State *L );
	virtual void Frame();
	virtual void ServerAudioStop( int soundId, const int *players, int count );
	virtual bool WantsData( unsigned int size );
	virtual void Data( const void *data, unsigned int size );
	virtual void Close();

	const char *SendSound( const void *data, size_t size, SoundMeta &meta, const int *players, int count, int *pBlob );
	void SpeechFrame();
	void GestureFrame();
	void Report( Spoken &spoken, const char *why );
	void Drop( Spoken &spoken );

	const SBExtrasHost *host;
	Rate clientSounds, scriptSounds;		// client
	Rate playerSounds[MAX_CLIENTS + 1];		// server
	std::vector< Record > records;
	std::deque< Spoken > speaking, sending;
	std::vector< Gesture > gestures;
};

static Side *s_pSides[2];	// server, client

static int Fail( const SBLuaApi *LUA, lua_State *L, const char *why )
{
	lua_pushnil( L );
	lua_pushstring( L, why );
	return 2;
}

static float Clamp( double value, float low, float high )
{
	// a NaN takes the low end
	return value >= low ? ( value <= high ? (float)value : high ) : low;
}

//-----------------------------------------------------------------------------
// Loudness: one RMS value a step, the loudest step is 1
//-----------------------------------------------------------------------------
static void Levels( const SBSoundData &sound, int steps, std::vector< float > &out )
{
	unsigned long long frames = sound.samples.size() / sound.channels;
	size_t count = (size_t)( ( frames * steps + sound.rate - 1 ) / sound.rate );
	out.resize( count );
	float peak = 0;
	for ( size_t n = 0; n < count; n++ )
	{
		size_t from = (size_t)( (unsigned long long)n * sound.rate / steps ) * sound.channels;
		size_t to = (size_t)( (unsigned long long)( n + 1 ) * sound.rate / steps ) * sound.channels;
		if ( to > sound.samples.size() )
			to = sound.samples.size();
		double sum = 0;
		for ( size_t i = from; i < to; i++ )
			sum += (double)sound.samples[i] * sound.samples[i];
		out[n] = to > from ? (float)( sqrt( sum / ( to - from ) ) / 32768 ) : 0;
		if ( out[n] > peak )
			peak = out[n];
	}
	// near silence stays silent rather than being turned up
	for ( size_t n = 0; n < count; n++ )
		out[n] = peak > 0.01f ? out[n] / peak : 0;
}

static void PushLevels( const SBLuaApi *LUA, lua_State *L, const std::vector< float > &levels )
{
	lua_createtable( L, (int)levels.size(), 0 );
	for ( size_t i = 0; i < levels.size(); i++ )
	{
		lua_pushnumber( L, levels[i] );
		lua_rawseti( L, -2, (int)i + 1 );
	}
}

static void Append( void *ctx, const void *data, unsigned int size )
{
	( (std::string *)ctx )->append( (const char *)data, size );
}

// only WAV and OGG files below sound/
static bool SoundPath( const char *path, size_t length )
{
	if ( length < 11 || length > 200 || strlen( path ) != length || strncmp( path, "sound/", 6 ) )
		return false;
	if ( strstr( path, ".." ) || strchr( path, ':' ) || strchr( path, '\\' ) || strstr( path, "//" ) )
		return false;
	const char *end = path + length - 4;
	return !strcmp( end, ".wav" ) || !strcmp( end, ".ogg" );
}

static const char *Measure( Side &side, const char *data, size_t length, int steps, std::vector< float > &levels, float *pSeconds )
{
	try
	{
		std::string file;
		if ( SoundPath( data, length ) )
		{
			if ( !side.host->ReadFile( data, Append, &file, SB_SOUND_MAX_BYTES ) )
				return "there is no such file, or it is too large";
			data = file.data();
			length = file.size();
		}
		SBSoundData sound;
		const char *error = SB_DecodeSound( data, length, sound );
		if ( error )
			return error;
		Levels( sound, steps, levels );
		*pSeconds = sound.Length();
		return NULL;
	}
	catch ( ... )
	{
		return "out of memory";
	}
}

template< int S > static int Envelope( lua_State *L )
{
	Side &side = *s_pSides[S];
	const SBLuaApi *LUA = &side.host->lua;
	size_t length;
	const char *data = luaL_checklstring( L, 1, &length );
	double steps = luaL_checknumber( L, 2 );
	luaL_argcheck( L, steps >= 5 && steps <= 100, 2, "5 to 100 steps a second" );

	std::vector< float > levels;
	float seconds = 0;
	const char *error = Measure( side, data, length, (int)steps, levels, &seconds );
	if ( error )
		return Fail( LUA, L, error );
	PushLevels( LUA, L, levels );
	lua_pushnumber( L, seconds );
	return 2;
}

//-----------------------------------------------------------------------------
// Client: sound.PlayData and channel:GetLevel
//-----------------------------------------------------------------------------
static void ReadFlags( const char *flags, SBSoundParams &params )
{
	params.b3D = strstr( flags, "3d" ) != NULL;
	params.bMono = strstr( flags, "mono" ) != NULL;
	params.bNoPlay = strstr( flags, "noplay" ) != NULL;
}

static int sound_PlayData( lua_State *L )
{
	Side &side = *s_pSides[1];
	const SBLuaApi *LUA = &side.host->lua;
	size_t length;
	const char *data = luaL_checklstring( L, 1, &length );
	const char *flags = luaL_optlstring( L, 2, "", NULL );
	luaL_checktype( L, 3, LUA_TFUNCTION );
	lua_settop( L, 3 );

	SBSoundParams params = SBSoundParams();
	ReadFlags( flags, params );
	params.volume = 1;
	params.entity = -1;
	int id = 0, errorId = 2;
	const char *error = NULL;
	if ( length > SB_SOUND_MAX_BYTES )
		error = "the file is too large";
	else if ( !SB_LooksLikeSound( data, length ) )
		error = "not a WAV or OGG file";
	else if ( !side.scriptSounds.Take( side.host->Time() ) )
	{
		errorId = 3;
		error = "too many sounds in a short time";
	}
	else
		errorId = side.host->PlaySound( data, (unsigned int)length, &params, &id, &error );

	lua_pushvalue( L, 3 );
	if ( !errorId )
	{
		side.host->PushSound( L, id );
		side.host->PCall( L, 1, 0 );
	}
	else
	{
		lua_pushnil( L );
		lua_pushinteger( L, errorId );
		lua_pushstring( L, error );
		side.host->PCall( L, 3, 0 );
	}
	return 0;
}

// the peak of the next twentieth of a second
static int channel_GetLevel( lua_State *L )
{
	Side &side = *s_pSides[1];
	const SBLuaApi *LUA = &side.host->lua;
	SBSoundWindow window;
	int peak = 0;
	if ( side.host->SoundWindow( L, 1, &window ) && window.at >= 0 )
	{
		long long from = (long long)( window.at * window.rate );
		long long to = from + window.rate / 20;
		if ( to > window.frames )
			to = window.frames;
		for ( long long i = from * window.channels; i < to * window.channels; i++ )
		{
			int value = window.samples[i] < 0 ? -window.samples[i] : window.samples[i];
			if ( value > peak )
				peak = value;
		}
	}
	lua_pushnumber( L, peak / 32768.0 );
	return 1;
}

//-----------------------------------------------------------------------------
// Client: the microphone. Any client script can record while the module is in
//-----------------------------------------------------------------------------
static int sbmic_Start( lua_State *L )
{
	const SBLuaApi *LUA = &s_pSides[1]->host->lua;
	const char *why = Mic_Start();
	lua_pushboolean( L, !why );
	if ( !why )
		return 1;
	lua_pushstring( L, why );
	return 2;
}

static int sbmic_Stop( lua_State *L )
{
	const SBLuaApi *LUA = &s_pSides[1]->host->lua;
	std::string wav;
	if ( !Mic_Stop( wav ) )
		return Fail( LUA, L, "nothing was recorded" );
	lua_pushlstring( L, wav.data(), wav.size() );
	return 1;
}

static int sbmic_IsRecording( lua_State *L )
{
	const SBLuaApi *LUA = &s_pSides[1]->host->lua;
	lua_pushboolean( L, Mic_Recording() );
	return 1;
}

static int sbmic_Available( lua_State *L )
{
	const SBLuaApi *LUA = &s_pSides[1]->host->lua;
	lua_pushboolean( L, Mic_Available() );
	return 1;
}

//-----------------------------------------------------------------------------
// Server: sounds that are sent to the clients
//-----------------------------------------------------------------------------
static void PutFloat( std::string &out, float value )
{
	out.append( (const char *)&value, 4 );
}

static void Put16( std::string &out, int value )
{
	out += (char)( value & 0xFF );
	out += (char)( ( value >> 8 ) & 0xFF );
}

// players and their quota, then the bytes to the core to be sent. NULL, or why
// not. meta.soundId is set
const char *Side::SendSound( const void *data, size_t size, SoundMeta &meta, const int *players, int count, int *pBlob )
{
	int allowed[MAX_CLIENTS];
	int n = 0, people = 0;
	for ( int i = 0; i < count && i < MAX_CLIENTS; i++ )
	{
		int player = players[i];
		if ( player < 1 || player > MAX_CLIENTS || !host->HasClient( player ) )
			continue;
		people++;
		if ( playerSounds[player].Take( host->Time() ) )
			allowed[n++] = player;
	}
	*pBlob = 0;
	if ( people && !n )
		return "too many sounds in a short time";

	if ( !meta.soundId )
		meta.soundId = host->NextSoundId();
	if ( !n )
		return NULL;

	int blob;
	try
	{
		std::string payload;
		payload.reserve( META_BYTES + size );
		Put16( payload, meta.soundId );
		PutFloat( payload, meta.startAt );
		payload += (char)( meta.b3D ? 1 : 0 );
		for ( int i = 0; i < 3; i++ )
			PutFloat( payload, meta.pos[i] );
		Put16( payload, meta.entity );
		payload += (char)(int)( meta.volume * 255 );
		payload.append( (const char *)data, size );
		blob = host->BlobCreate( payload.data(), (unsigned int)payload.size() );
	}
	catch ( ... )
	{
		return "out of memory";
	}
	int queued = 0;
	for ( int i = 0; blob && i < n; i++ )
		queued += host->BlobQueue( blob, allowed[i] );
	if ( !queued )
	{
		host->BlobRelease( blob );
		return "too much is waiting to be sent";
	}
	Record record = { blob, meta.soundId };
	records.push_back( record );
	*pBlob = blob;
	return NULL;
}

// decoded once here so what clients would refuse is refused at once
static const char *Check( const char *data, size_t length )
{
	if ( length > SB_SOUND_MAX_BYTES )
		return "the file is too large";
	try
	{
		SBSoundData sound;
		return SB_DecodeSound( data, length, sound );
	}
	catch ( ... )
	{
		return "out of memory";
	}
}

static int sbaudio_PlayData( lua_State *L )
{
	Side &side = *s_pSides[0];
	const SBLuaApi *LUA = &side.host->lua;
	luaL_checktype( L, 1, LUA_TTABLE );
	lua_settop( L, 1 );
	lua_getfield( L, 1, "data" );		// 2
	lua_getfield( L, 1, "players" );	// 3
	lua_getfield( L, 1, "pos" );		// 4
	lua_getfield( L, 1, "entity" );		// 5
	lua_getfield( L, 1, "volume" );		// 6
	lua_getfield( L, 1, "delay" );		// 7

	size_t length;
	const char *data = luaL_checklstring( L, 2, &length );
	SoundMeta meta = SoundMeta();
	if ( !lua_isnil( L, 4 ) )
	{
		side.host->CheckVector( L, 4, meta.pos );
		meta.b3D = true;
	}
	meta.entity = -1;
	unsigned long handle;
	if ( !lua_isnil( L, 5 ) )
		meta.entity = side.host->CheckEntity( L, 5, &handle );
	meta.volume = Clamp( luaL_optnumber( L, 6, 1 ), 0, 1 );
	meta.startAt = side.host->CurTime() + Clamp( luaL_optnumber( L, 7, 1 ), 0, 60 );
	int players[MAX_CLIENTS];
	int count = side.host->CheckPlayers( L, 3, players, MAX_CLIENTS );

	const char *error = Check( data, length );
	int blob;
	if ( !error )
		error = side.SendSound( data, length, meta, players, count, &blob );
	if ( error )
		return Fail( LUA, L, error );
	lua_pushinteger( L, meta.soundId );
	return 1;
}

void Side::ServerAudioStop( int soundId, const int *players, int count )
{
	for ( size_t r = 0; r < records.size(); r++ )
	{
		if ( soundId && records[r].soundId != soundId )
			continue;
		for ( int i = 0; i < count; i++ )
			host->BlobCancel( records[r].blob, players[i] );
	}
	// voices not sent yet: dropped, without their done
	std::deque< Spoken > *queues[] = { &speaking, &sending };
	for ( int q = 0; q < 2; q++ )
	{
		for ( size_t i = 0; i < queues[q]->size(); )
		{
			Spoken &spoken = ( *queues[q] )[i];
			if ( soundId && spoken.soundId != soundId )
				i++;
			else
			{
				Drop( spoken );
				queues[q]->erase( queues[q]->begin() + i );
			}
		}
	}
}

// a sound from the server. Asked at the first chunk, before anything is kept
bool Side::WantsData( unsigned int size )
{
	return host->client && size > META_BYTES && size <= SB_SOUND_MAX_BYTES + META_BYTES &&
		   host->ServerAudioAllowed() && clientSounds.Take( host->Time() );
}

void Side::Data( const void *data, unsigned int size )
{
	if ( !host->client || size <= META_BYTES || !host->ServerAudioAllowed() )
		return;
	const unsigned char *p = (const unsigned char *)data;
	SBSoundParams params = SBSoundParams();
	params.serverId = p[0] | ( p[1] << 8 );
	memcpy( &params.startAt, p + 2, 4 );
	params.b3D = p[6] != 0;
	memcpy( params.pos, p + 7, 12 );
	params.entity = (short)( p[19] | ( p[20] << 8 ) );
	params.volume = p[21] / 255.0f;
	// what came late starts from its beginning rather than in the middle
	float now = host->CurTime();
	if ( !( params.startAt >= now && params.startAt <= now + 60 ) )
		params.startAt = now;
	if ( !params.serverId )
		return;
	int id;
	const char *error = NULL;
	if ( host->PlaySound( p + META_BYTES, size - META_BYTES, &params, &id, &error ) )
	{
		char line[256];
		snprintf( line, sizeof( line ), "sound: %s", error );
		host->Log( line );
	}
}

//-----------------------------------------------------------------------------
// Server: speech
//-----------------------------------------------------------------------------
static int sbtts_Speak( lua_State *L )
{
	Side &side = *s_pSides[0];
	const SBLuaApi *LUA = &side.host->lua;
	luaL_checktype( L, 1, LUA_TTABLE );
	lua_settop( L, 1 );
	lua_getfield( L, 1, "text" );		// 2
	lua_getfield( L, 1, "voice" );		// 3
	lua_getfield( L, 1, "rate" );		// 4
	lua_getfield( L, 1, "entity" );		// 5
	lua_getfield( L, 1, "steps" );		// 6
	lua_getfield( L, 1, "done" );		// 7

	size_t textLength, voiceLength;
	const char *text = luaL_checklstring( L, 2, &textLength );
	const char *voice = luaL_optlstring( L, 3, "", &voiceLength );
	int rate = (int)Clamp( luaL_optnumber( L, 4, 0 ), -10, 10 );
	int entity = -1;
	unsigned long handle = 0;
	if ( !lua_isnil( L, 5 ) )
		entity = side.host->CheckEntity( L, 5, &handle );
	int steps = (int)Clamp( luaL_optnumber( L, 6, 20 ), 5, 100 );
	if ( !lua_isnil( L, 7 ) )
		luaL_checktype( L, 7, LUA_TFUNCTION );

	const char *why = NULL;
	if ( !Speech_Available() )
		why = "speech needs Windows, or eSpeak NG (libespeak-ng.so.1)";
	else if ( !textLength || strlen( text ) != textLength )
		why = "no text";
	else if ( textLength > SPEECH_MAX_TEXT )
		why = "the text is too long";
	else if ( voiceLength > 128 )
		why = "no such voice";
	else if ( side.speaking.size() + side.sending.size() >= SPEECH_MAX_WAITING )
		why = "too much is waiting to be spoken";
	if ( why )
	{
		lua_pushboolean( L, 0 );
		lua_pushstring( L, why );
		return 2;
	}

	// kept by the main state: the one calling may be a coroutine
	int done = LUA_NOREF;
	lua_State *mainState = side.host->State();
	if ( !lua_isnil( L, 7 ) )
	{
		lua_pushvalue( L, 7 );
		if ( L != mainState )
			lua_xmove( L, mainState, 1 );
		done = luaL_ref( mainState, LUA_REGISTRYINDEX );
	}
	Spoken spoken = Spoken();
	spoken.text.assign( text, textLength );
	spoken.voice.assign( voice, voiceLength );
	spoken.rate = rate;
	spoken.steps = steps;
	spoken.done = done;
	spoken.entity = entity;
	spoken.handle = handle;
	spoken.soundId = side.host->NextSoundId();
	side.speaking.push_back( spoken );
	lua_pushboolean( L, 1 );
	lua_pushinteger( L, spoken.soundId );
	return 2;
}

static int sbtts_Voices( lua_State *L )
{
	Side &side = *s_pSides[0];
	const SBLuaApi *LUA = &side.host->lua;
	static std::vector< std::string > s_Voices;
	if ( s_Voices.empty() )
		Speech_Voices( s_Voices );
	lua_createtable( L, (int)s_Voices.size(), 0 );
	for ( size_t i = 0; i < s_Voices.size(); i++ )
	{
		lua_pushlstring( L, s_Voices[i].data(), s_Voices[i].size() );
		lua_rawseti( L, -2, (int)i + 1 );
	}
	return 1;
}

// done( seconds, levels ), or done( nil, why )
void Side::Report( Spoken &spoken, const char *why )
{
	const SBLuaApi *LUA = &host->lua;
	lua_State *L = host->State();
	if ( !L || spoken.done == LUA_NOREF )
		return;
	lua_rawgeti( L, LUA_REGISTRYINDEX, spoken.done );
	luaL_unref( L, LUA_REGISTRYINDEX, spoken.done );
	spoken.done = LUA_NOREF;
	if ( why )
	{
		lua_pushnil( L );
		lua_pushstring( L, why );
	}
	else
	{
		lua_pushnumber( L, spoken.seconds );
		PushLevels( LUA, L, spoken.levels );
	}
	host->PCall( L, 2, 0 );
}

void Side::Drop( Spoken &spoken )
{
	const SBLuaApi *LUA = &host->lua;
	if ( spoken.job )
		Speech_Free( spoken.job );
	spoken.job = NULL;
	lua_State *L = host->State();
	if ( L && spoken.done != LUA_NOREF )
		luaL_unref( L, LUA_REGISTRYINDEX, spoken.done );
	spoken.done = LUA_NOREF;
}

// the samples as a WAV file
static void MakeWave( const std::vector< short > &samples, std::string &out )
{
	unsigned int bytes = (unsigned int)samples.size() * 2;
	unsigned int values[] = { bytes + 36, 16, 1 | ( 1 << 16 ), SB_SPEECH_RATE, SB_SPEECH_RATE * 2, 2 | ( 16 << 16 ), bytes };
	out.reserve( 44 + bytes );
	out.assign( "RIFF" );
	out.append( (const char *)&values[0], 4 );
	out.append( "WAVEfmt " );
	out.append( (const char *)&values[1], 20 );
	out.append( "data" );
	out.append( (const char *)&values[6], 4 );
	out.append( (const char *)&samples[0], bytes );
}

// one voice is made at a time, then sent; done runs when it has been sent
void Side::SpeechFrame()
{
	if ( !speaking.empty() )
	{
		Spoken &front = speaking.front();
		if ( !front.job )
		{
			front.job = Speech_Start( front.text, front.voice, front.rate );
			if ( !front.job )
			{
				Spoken spoken = front;
				speaking.pop_front();
				Report( spoken, "could not start" );
			}
		}
		else if ( Speech_Finished( front.job ) )
		{
			Spoken spoken = front;
			speaking.pop_front();
			std::string error;
			const char *why = NULL;
			try
			{
				SBSoundData sound;
				sound.rate = SB_SPEECH_RATE;
				sound.channels = 1;
				if ( !Speech_Result( spoken.job, sound.samples, error ) )
					why = error.c_str();
				else if ( spoken.entity >= 0 && host->EntityIndex( spoken.handle ) < 0 )
					why = "the entity is gone";
				else
				{
					Levels( sound, spoken.steps, spoken.levels );
					spoken.seconds = sound.Length();
					std::string wave;
					MakeWave( sound.samples, wave );
					SoundMeta meta = SoundMeta();
					meta.soundId = spoken.soundId;
					meta.entity = spoken.entity;
					meta.volume = 1;
					meta.startAt = host->CurTime();
					int players[MAX_CLIENTS], count = 0;
					for ( int i = 1; i <= host->MaxPlayers() && i <= MAX_CLIENTS; i++ )
						players[count++] = i;
					why = SendSound( wave.data(), wave.size(), meta, players, count, &spoken.blob );
				}
			}
			catch ( ... )
			{
				why = "out of memory";
			}
			Speech_Free( spoken.job );
			spoken.job = NULL;
			if ( why )
				Report( spoken, why );
			else
			{
				spoken.since = host->Time();
				sending.push_back( spoken );
			}
		}
	}
	if ( !sending.empty() )
	{
		Spoken &front = sending.front();
		if ( !front.blob || !host->BlobPending( front.blob ) || host->Time() - front.since > SPEECH_SEND_WAIT )
		{
			Spoken spoken = front;
			sending.pop_front();
			Report( spoken, NULL );
		}
	}
}

//-----------------------------------------------------------------------------
// Server: a layer of an sb_animated that plays once and fades
//-----------------------------------------------------------------------------
// the weight at a point of the sequence
static float Fade( const Gesture &gesture, float at, float seconds )
{
	float scale = 1;
	if ( gesture.blendIn > 0 && at < gesture.blendIn )
		scale = at / gesture.blendIn;
	if ( gesture.blendOut > 0 && seconds - at < gesture.blendOut )
		scale = fminf( scale, ( seconds - at ) / gesture.blendOut );
	scale = Clamp( scale, 0, 1 );
	return gesture.weight * scale * scale * ( 3 - 2 * scale );
}

static int sbox_PlayGesture( lua_State *L )
{
	Side &side = *s_pSides[0];
	const SBLuaApi *LUA = &side.host->lua;
	const SBExtrasHost *host = side.host;
	Gesture gesture;
	gesture.ent = host->CheckAnimated( L, 1 );
	gesture.sequence = (int)luaL_checkinteger( L, 2 );
	gesture.weight = Clamp( luaL_optnumber( L, 3, 1 ), 0, 1 );
	gesture.blendIn = Clamp( luaL_optnumber( L, 4, 0.2 ), 0, 10 );
	gesture.blendOut = Clamp( luaL_optnumber( L, 5, 0.2 ), 0, 10 );
	if ( gesture.sequence < 0 || gesture.sequence >= host->SequenceCount( gesture.ent ) )
		return Fail( LUA, L, "no such sequence" );

	// its own layer when it already plays it, else the highest empty one:
	// scripts number theirs from 1
	gesture.layer = 0;
	SBLayer info;
	size_t old = side.gestures.size();
	for ( size_t i = 0; i < side.gestures.size(); i++ )
	{
		const Gesture &other = side.gestures[i];
		if ( other.ent == gesture.ent && other.sequence == gesture.sequence &&
			 host->LayerInfo( other.ent, other.layer, &info ) && info.active && !info.looping && info.sequence == other.sequence )
		{
			gesture.layer = other.layer;
			old = i;
		}
	}
	for ( int layer = host->LayerCount(); layer >= 1 && !gesture.layer; layer-- )
	{
		if ( host->LayerInfo( gesture.ent, layer, &info ) && !info.active )
			gesture.layer = layer;
	}
	if ( !gesture.layer )
		return Fail( LUA, L, "no layer is free" );

	host->LayerPlayOnce( gesture.ent, gesture.layer, gesture.sequence );
	if ( !host->LayerInfo( gesture.ent, gesture.layer, &info ) || !info.active )
		return Fail( LUA, L, "could not play it" );
	// such as a pose of one frame, which would never end
	if ( !( info.seconds > 0 ) )
	{
		host->LayerPlayOnce( gesture.ent, gesture.layer, -1 );
		return Fail( LUA, L, "that sequence has no length" );
	}
	host->LayerWeight( gesture.ent, gesture.layer, Fade( gesture, 0, info.seconds ) );
	if ( old < side.gestures.size() )
		side.gestures[old] = gesture;
	else
		side.gestures.push_back( gesture );
	lua_pushnumber( L, info.seconds );
	return 1;
}

void Side::GestureFrame()
{
	for ( size_t i = 0; i < gestures.size(); )
	{
		const Gesture &gesture = gestures[i];
		SBLayer info;
		// gone, or a script has put something else on the layer
		bool keep = host->LayerInfo( gesture.ent, gesture.layer, &info ) && info.active && !info.looping &&
					info.sequence == gesture.sequence;
		if ( keep && info.cycle >= 1 )
		{
			host->LayerPlayOnce( gesture.ent, gesture.layer, -1 );
			keep = false;
		}
		if ( keep )
		{
			host->LayerWeight( gesture.ent, gesture.layer, Fade( gesture, info.cycle * info.seconds, info.seconds ) );
			i++;
		}
		else
			gestures.erase( gestures.begin() + i );
	}
}

//-----------------------------------------------------------------------------
// The game
//-----------------------------------------------------------------------------
// adds a function to a library, which is made when it is not there
static void Extend( const SBLuaApi *LUA, lua_State *L, const char *library, const char *name, lua_CFunction function )
{
	lua_getfield( L, LUA_GLOBALSINDEX, library );
	if ( !lua_istable( L, -1 ) )
	{
		lua_pop( L, 1 );
		lua_createtable( L, 0, 4 );
		lua_pushvalue( L, -1 );
		lua_setfield( L, LUA_GLOBALSINDEX, library );
	}
	lua_pushcfunction( L, function );
	lua_setfield( L, -2, name );
	lua_pop( L, 1 );
}

void Side::LuaOpen( lua_State *L )
{
	const SBLuaApi *LUA = &host->lua;
	if ( host->client )
	{
		Extend( LUA, L, "sound", "PlayData", sound_PlayData );
		Extend( LUA, L, "sbaudio", "Envelope", Envelope< 1 > );
		Extend( LUA, L, "sbmic", "Start", sbmic_Start );
		Extend( LUA, L, "sbmic", "Stop", sbmic_Stop );
		Extend( LUA, L, "sbmic", "IsRecording", sbmic_IsRecording );
		Extend( LUA, L, "sbmic", "Available", sbmic_Available );
		// the sounds of sound.PlayURL, which are their own __index
		lua_getfield( L, LUA_REGISTRYINDEX, "SBAudioChannel" );
		if ( lua_istable( L, -1 ) )
		{
			lua_pushcfunction( L, channel_GetLevel );
			lua_setfield( L, -2, "GetLevel" );
		}
		lua_pop( L, 1 );
	}
	else
	{
		Extend( LUA, L, "sbaudio", "PlayData", sbaudio_PlayData );
		Extend( LUA, L, "sbaudio", "Envelope", Envelope< 0 > );
		Extend( LUA, L, "sbtts", "Speak", sbtts_Speak );
		Extend( LUA, L, "sbtts", "Voices", sbtts_Voices );
		Extend( LUA, L, "sbox", "PlayGesture", sbox_PlayGesture );
	}
}

// the level is over: threads stop and references go before the state closes
void Side::LuaClose( lua_State *L )
{
	if ( host->client )
	{
		std::string unused;
		Mic_Stop( unused );
	}
	for ( size_t i = 0; i < speaking.size(); i++ )
		Drop( speaking[i] );
	for ( size_t i = 0; i < sending.size(); i++ )
		Drop( sending[i] );
	speaking.clear();
	sending.clear();
	for ( size_t i = 0; i < records.size(); i++ )
		host->BlobRelease( records[i].blob );
	records.clear();
	gestures.clear();
}

void Side::Frame()
{
	if ( host->client )
		Mic_Frame();
	if ( host->client || !host->State() )
		return;
	SpeechFrame();
	GestureFrame();
	for ( size_t i = 0; i < records.size(); )
	{
		if ( host->BlobPending( records[i].blob ) )
			i++;
		else
		{
			host->BlobRelease( records[i].blob );
			records.erase( records.begin() + i );
		}
	}
}

void Side::Close()
{
	lua_State *L = host->State();
	LuaClose( L );
	s_pSides[ host->client ? 1 : 0 ] = NULL;
	delete this;
}

extern "C"
#ifdef _WIN32
__declspec( dllexport )
#else
__attribute__(( visibility( "default" ) ))
#endif
ISBExtras *SBExtras_Open( int version, const SBExtrasHost *host )
{
	if ( version != SB_EXTRAS_VERSION || !host || host->version != SB_EXTRAS_VERSION || host->size != (int)sizeof( SBExtrasHost ) )
		return NULL;
	Side *side = new Side( host );
	s_pSides[ host->client ? 1 : 0 ] = side;
	return side;
}
