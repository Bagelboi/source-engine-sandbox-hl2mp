//===========================================================================//
//
// Purpose: see speech.h
//
//===========================================================================//

#include "speech.h"

#ifdef _WIN32

#include <windows.h>
#include <sapi.h>
#include <string.h>

struct SpeechJob
{
	std::wstring text, voice;
	int rate;
	volatile LONG cancel;
	HANDLE thread;
	std::vector< short > samples;
	std::string error;
};

// the format of what is written to the stream, SPDFID_WaveFormatEx
static const GUID s_WaveFormat = { 0xC31ADBAE, 0x527F, 0x4ff5, { 0xA2, 0x30, 0xF6, 0x2B, 0xB6, 0x1F, 0xF7, 0x0C } };

static std::wstring Wide( const std::string &text )
{
	int length = MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), NULL, 0 );
	std::wstring out( length > 0 ? length : 0, 0 );
	if ( length > 0 )
		MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), &out[0], length );
	return out;
}

static std::string Utf8( const wchar_t *text )
{
	int length = WideCharToMultiByte( CP_UTF8, 0, text, -1, NULL, 0, NULL, NULL );
	if ( length <= 1 )
		return std::string();
	std::string out( length, 0 );
	WideCharToMultiByte( CP_UTF8, 0, text, -1, &out[0], length, NULL, NULL );
	out.resize( length - 1 );
	return out;
}

template< class T > static void Release( T *&p )
{
	if ( p )
		p->Release();
	p = NULL;
}

// calls use( token, name ) for every installed voice until it returns true
template< class F > static void EachVoice( F use )
{
	ISpObjectTokenCategory *category = NULL;
	IEnumSpObjectTokens *tokens = NULL;
	if ( SUCCEEDED( CoCreateInstance( __uuidof( SpObjectTokenCategory ), NULL, CLSCTX_ALL, __uuidof( ISpObjectTokenCategory ), (void **)&category ) ) &&
		 SUCCEEDED( category->SetId( L"HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Speech\\Voices", FALSE ) ) &&
		 SUCCEEDED( category->EnumTokens( NULL, NULL, &tokens ) ) )
	{
		ISpObjectToken *token = NULL;
		ULONG got = 0;
		bool done = false;
		while ( !done && tokens->Next( 1, &token, &got ) == S_OK && got )
		{
			wchar_t *name = NULL;
			if ( SUCCEEDED( token->GetStringValue( NULL, &name ) ) && name )
			{
				done = use( token, name );
				CoTaskMemFree( name );
			}
			Release( token );
		}
	}
	Release( tokens );
	Release( category );
}

static std::wstring Lower( std::wstring text )
{
	for ( size_t i = 0; i < text.size(); i++ )
		text[i] = (wchar_t)(ULONG_PTR)CharLowerW( (LPWSTR)(ULONG_PTR)text[i] );
	return text;
}

struct PickVoice
{
	PickVoice( ISpVoice *v, const std::wstring &w, bool &f ) : voice( v ), wanted( w ), found( f ) {}
	bool operator()( ISpObjectToken *token, const wchar_t *name )
	{
		if ( Lower( name ).find( wanted ) == std::wstring::npos )
			return false;
		found = SUCCEEDED( voice->SetVoice( token ) );
		return true;
	}
	ISpVoice *voice;
	std::wstring wanted;
	bool &found;
};

static const char *Synthesize( SpeechJob *job )
{
	ISpVoice *voice = NULL;
	ISpStream *stream = NULL;
	IStream *memory = NULL;
	const char *error = "Windows speech is not working";

	WAVEFORMATEX format;
	memset( &format, 0, sizeof( format ) );
	format.wFormatTag = WAVE_FORMAT_PCM;
	format.nChannels = 1;
	format.nSamplesPerSec = SB_SPEECH_RATE;
	format.wBitsPerSample = 16;
	format.nBlockAlign = 2;
	format.nAvgBytesPerSec = SB_SPEECH_RATE * 2;

	if ( SUCCEEDED( CoCreateInstance( __uuidof( SpVoice ), NULL, CLSCTX_ALL, __uuidof( ISpVoice ), (void **)&voice ) ) &&
		 SUCCEEDED( CreateStreamOnHGlobal( NULL, TRUE, &memory ) ) &&
		 SUCCEEDED( CoCreateInstance( __uuidof( SpStream ), NULL, CLSCTX_ALL, __uuidof( ISpStream ), (void **)&stream ) ) &&
		 SUCCEEDED( stream->SetBaseStream( memory, s_WaveFormat, &format ) ) &&
		 SUCCEEDED( voice->SetOutput( stream, TRUE ) ) )
	{
		bool found = job->voice.empty();
		if ( !found )
			EachVoice( PickVoice( voice, Lower( job->voice ), found ) );
		voice->SetRate( job->rate );
		if ( !found )
			error = "no such voice";
		// SPF_IS_NOT_XML: a script's text cannot carry SAPI or SSML tags
		else if ( SUCCEEDED( voice->Speak( job->text.c_str(), SPF_ASYNC | SPF_IS_NOT_XML, NULL ) ) )
		{
			HRESULT done = S_FALSE;
			while ( ( done = voice->WaitUntilDone( 50 ) ) == S_FALSE && !job->cancel )
				;
			if ( job->cancel )
				voice->Speak( NULL, SPF_PURGEBEFORESPEAK, NULL );
			STATSTG stat;
			LARGE_INTEGER start;
			start.QuadPart = 0;
			if ( !job->cancel && done == S_OK && SUCCEEDED( memory->Stat( &stat, STATFLAG_NONAME ) ) &&
				 stat.cbSize.QuadPart > 1 && stat.cbSize.QuadPart < 30 * 1024 * 1024 &&
				 SUCCEEDED( memory->Seek( start, STREAM_SEEK_SET, NULL ) ) )
			{
				job->samples.resize( (size_t)stat.cbSize.QuadPart / 2 );
				ULONG read = 0;
				if ( SUCCEEDED( memory->Read( &job->samples[0], (ULONG)( job->samples.size() * 2 ), &read ) ) && read > 1 )
				{
					job->samples.resize( read / 2 );
					error = NULL;
				}
			}
		}
	}
	Release( voice );
	Release( stream );
	Release( memory );
	return error;
}

static DWORD WINAPI SpeakThread( LPVOID parameter )
{
	SpeechJob *job = (SpeechJob *)parameter;
	HRESULT com = CoInitializeEx( NULL, COINIT_MULTITHREADED );
	try
	{
		const char *error = SUCCEEDED( com ) ? Synthesize( job ) : "Windows speech is not working";
		if ( error )
			job->error = error;
	}
	catch ( ... )
	{
		job->samples.clear();
		job->error = "out of memory";
	}
	if ( SUCCEEDED( com ) )
		CoUninitialize();
	return 0;
}

bool Speech_Available() { return true; }

SpeechJob *Speech_Start( const std::string &utf8, const std::string &voice, int rate )
{
	SpeechJob *job = new SpeechJob;
	job->text = Wide( utf8 );
	job->voice = Wide( voice );
	job->rate = rate;
	job->cancel = 0;
	job->thread = CreateThread( NULL, 0, SpeakThread, job, 0, NULL );
	if ( !job->thread )
	{
		delete job;
		return NULL;
	}
	return job;
}

bool Speech_Finished( SpeechJob *job )
{
	return WaitForSingleObject( job->thread, 0 ) == WAIT_OBJECT_0;
}

bool Speech_Result( SpeechJob *job, std::vector< short > &samples, std::string &error )
{
	if ( !job->error.empty() || job->samples.empty() )
	{
		error = job->error.empty() ? "nothing was said" : job->error;
		return false;
	}
	samples.swap( job->samples );
	return true;
}

void Speech_Free( SpeechJob *job )
{
	InterlockedExchange( &job->cancel, 1 );
	// the thread runs code of this module: it has to be gone before an unload
	WaitForSingleObject( job->thread, INFINITE );
	CloseHandle( job->thread );
	delete job;
}

struct ListVoices
{
	ListVoices( std::vector< std::string > &n ) : names( n ) {}
	bool operator()( ISpObjectToken *, const wchar_t *name )
	{
		names.push_back( Utf8( name ) );
		return names.size() >= 64;
	}
	std::vector< std::string > &names;
};

static DWORD WINAPI VoicesThread( LPVOID parameter )
{
	if ( SUCCEEDED( CoInitializeEx( NULL, COINIT_MULTITHREADED ) ) )
	{
		try
		{
			EachVoice( ListVoices( *(std::vector< std::string > *)parameter ) );
		}
		catch ( ... )
		{
		}
		CoUninitialize();
	}
	return 0;
}

// waits: the registry is small. A thread so COM of the game's thread is left alone
void Speech_Voices( std::vector< std::string > &names )
{
	HANDLE thread = CreateThread( NULL, 0, VoicesThread, &names, 0, NULL );
	if ( thread )
	{
		WaitForSingleObject( thread, INFINITE );
		CloseHandle( thread );
	}
}

#else // !_WIN32

// eSpeak NG, when it is installed. Its library is looked for at run time, so
// that the module works without it, and declared here (speak_lib.h) so that it
// builds without it.

#include <ctype.h>
#include <dlfcn.h>
#include <math.h>
#include <pthread.h>
#include <string.h>
#include <atomic>

struct EspeakVoice
{
	const char *name;
	const char *languages;		// a priority byte, then the name of the first
	const char *identifier;
	unsigned char gender, age, variant, xx1;
	int score;
	void *spare;
};

static int ( *s_Initialize )( int output, int buflength, const char *path, int options );
static void ( *s_SetSynthCallback )( int ( *callback )( short *wav, int count, void *events ) );
static int ( *s_SetVoiceByName )( const char *name );
static int ( *s_SetParameter )( int parameter, int value, int relative );
static int ( *s_Synth )( const void *text, size_t size, unsigned int position, int positionType,
	unsigned int endPosition, unsigned int flags, unsigned int *id, void *user );
static const EspeakVoice **( *s_ListVoices )( EspeakVoice *spec );

#define ESPEAK_SYNCHRONOUS		2		// to the callback, before Synth returns
#define ESPEAK_DONT_EXIT		0x8000
#define ESPEAK_CHARACTER		1
#define ESPEAK_UTF8				1		// and neither SSML nor phoneme codes
#define ESPEAK_RATE				1
#define ESPEAK_MAX_SAMPLES		( 30 * 1024 * 1024 / 2 )

struct SpeechJob
{
	std::string text, voice;
	int rate;
	std::atomic< bool > cancel;
	std::atomic< bool > finished;
	pthread_t thread;
	std::vector< short > samples;
	std::string error;
};

struct Voice
{
	std::string name;
	std::string id;			// what eSpeak calls it
};

// the library has one state for the whole process
static pthread_mutex_t s_Lock = PTHREAD_MUTEX_INITIALIZER;
static int s_nRate;			// of what it makes; 0 until it is loaded, -1: it cannot be
static std::vector< Voice > s_Voices;
static SpeechJob *s_pSpeaking;

static std::string Lower( std::string text )
{
	for ( size_t i = 0; i < text.size(); i++ )
		text[i] = (char)tolower( (unsigned char)text[i] );
	return text;
}

static int Spoken( short *wav, int count, void * )
{
	SpeechJob *job = s_pSpeaking;
	if ( !job || job->cancel || job->samples.size() + ( count > 0 ? count : 0 ) > ESPEAK_MAX_SAMPLES )
		return 1;			// stop
	if ( wav && count > 0 )
		job->samples.insert( job->samples.end(), wav, wav + count );
	return 0;
}

// with the lock held
static bool Load()
{
	if ( s_nRate )
		return s_nRate > 0;
	s_nRate = -1;
	// stays loaded: it is not made to be taken out again
	void *library = dlopen( "libespeak-ng.so.1", RTLD_NOW | RTLD_LOCAL );
	if ( !library )
		return false;
	*(void **)&s_Initialize = dlsym( library, "espeak_Initialize" );
	*(void **)&s_SetSynthCallback = dlsym( library, "espeak_SetSynthCallback" );
	*(void **)&s_SetVoiceByName = dlsym( library, "espeak_SetVoiceByName" );
	*(void **)&s_SetParameter = dlsym( library, "espeak_SetParameter" );
	*(void **)&s_Synth = dlsym( library, "espeak_Synth" );
	*(void **)&s_ListVoices = dlsym( library, "espeak_ListVoices" );
	if ( !s_Initialize || !s_SetSynthCallback || !s_SetVoiceByName || !s_SetParameter || !s_Synth || !s_ListVoices )
		return false;
	int rate = s_Initialize( ESPEAK_SYNCHRONOUS, 0, NULL, ESPEAK_DONT_EXIT );
	if ( rate <= 0 )
		return false;

	// different people first: eSpeak has one voice a language, and variants of it
	static const char *people[][2] = {
		{ "English (America), male 1", "en-us+m1" }, { "English (America), female 1", "en-us+f3" },
		{ "English (Great Britain), male 1", "en-gb+m3" }, { "English (America), male 2", "en-us+m7" },
		{ "English (Great Britain), female 1", "en-gb+f4" } };
	for ( size_t i = 0; i < sizeof( people ) / sizeof( people[0] ); i++ )
	{
		Voice voice = { people[i][0], people[i][1] };
		s_Voices.push_back( voice );
	}
	const EspeakVoice **voices = s_ListVoices( NULL );
	for ( int i = 0; voices && voices[i]; i++ )
	{
		if ( !voices[i]->name || !voices[i]->languages || !voices[i]->languages[0] )
			continue;
		Voice voice = { voices[i]->name, voices[i]->languages + 1 };
		s_Voices.push_back( voice );
	}
	s_nRate = rate;
	return true;
}

static const char *Synthesize( SpeechJob *job )
{
	if ( !Load() )
		return "eSpeak NG is not working";
	std::string wanted = Lower( job->voice ), id = job->voice.empty() ? "en-us" : "";
	for ( size_t i = 0; i < s_Voices.size() && id.empty(); i++ )
	{
		if ( Lower( s_Voices[i].name ).find( wanted ) != std::string::npos || s_Voices[i].id == wanted )
			id = s_Voices[i].id;
	}
	if ( id.empty() || s_SetVoiceByName( id.c_str() ) != 0 )
		return "no such voice";
	// -10 to 10 is a third to three times the normal speed, as it is for SAPI
	int words = (int)( 175 * pow( 3.0, job->rate / 10.0 ) );
	s_SetParameter( ESPEAK_RATE, words < 80 ? 80 : words > 450 ? 450 : words, 0 );
	s_SetSynthCallback( Spoken );
	s_pSpeaking = job;
	int result = s_Synth( job->text.c_str(), job->text.size() + 1, 0, ESPEAK_CHARACTER, 0, ESPEAK_UTF8, NULL, NULL );
	s_pSpeaking = NULL;
	if ( result != 0 )
		return "eSpeak NG is not working";

	if ( s_nRate != SB_SPEECH_RATE && !job->samples.empty() )
	{
		std::vector< short > out( (size_t)( (double)job->samples.size() * SB_SPEECH_RATE / s_nRate ) );
		for ( size_t i = 0; i < out.size(); i++ )
		{
			double at = (double)i * s_nRate / SB_SPEECH_RATE;
			size_t a = (size_t)at, b = a + 1 < job->samples.size() ? a + 1 : a;
			out[i] = (short)( job->samples[a] * ( 1 - ( at - a ) ) + job->samples[b] * ( at - a ) );
		}
		job->samples.swap( out );
	}
	return NULL;
}

static void *SpeakThread( void *parameter )
{
	SpeechJob *job = (SpeechJob *)parameter;
	pthread_mutex_lock( &s_Lock );
	try
	{
		const char *error = job->cancel ? "cancelled" : Synthesize( job );
		if ( error )
			job->error = error;
	}
	catch ( ... )
	{
		s_pSpeaking = NULL;
		job->samples.clear();
		job->error = "out of memory";
	}
	pthread_mutex_unlock( &s_Lock );
	job->finished = true;
	return NULL;
}

bool Speech_Available()
{
	static int s_nAvailable = -1;
	if ( s_nAvailable < 0 )
	{
		// only whether it is there: starting it is for the thread
		void *library = dlopen( "libespeak-ng.so.1", RTLD_LAZY | RTLD_LOCAL );
		s_nAvailable = library != NULL;
		if ( library )
			dlclose( library );
	}
	return s_nAvailable != 0;
}

SpeechJob *Speech_Start( const std::string &utf8, const std::string &voice, int rate )
{
	SpeechJob *job = new SpeechJob;
	job->text = utf8;
	job->voice = voice;
	job->rate = rate;
	job->cancel = false;
	job->finished = false;
	if ( pthread_create( &job->thread, NULL, SpeakThread, job ) != 0 )
	{
		delete job;
		return NULL;
	}
	return job;
}

bool Speech_Finished( SpeechJob *job ) { return job->finished; }

bool Speech_Result( SpeechJob *job, std::vector< short > &samples, std::string &error )
{
	if ( !job->error.empty() || job->samples.empty() )
	{
		error = job->error.empty() ? "nothing was said" : job->error;
		return false;
	}
	samples.swap( job->samples );
	return true;
}

void Speech_Free( SpeechJob *job )
{
	job->cancel = true;
	// the thread runs code of this module: it has to be gone before an unload
	pthread_join( job->thread, NULL );
	delete job;
}

void Speech_Voices( std::vector< std::string > &names )
{
	pthread_mutex_lock( &s_Lock );
	if ( Load() )
	{
		for ( size_t i = 0; i < s_Voices.size() && names.size() < 64; i++ )
			names.push_back( s_Voices[i].name );
	}
	pthread_mutex_unlock( &s_Lock );
}

#endif
