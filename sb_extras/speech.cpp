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

struct SpeechJob {};

bool Speech_Available() { return false; }
SpeechJob *Speech_Start( const std::string &, const std::string &, int ) { return NULL; }
bool Speech_Finished( SpeechJob * ) { return true; }
bool Speech_Result( SpeechJob *, std::vector< short > &, std::string &error )
{
	error = "speech is only available on Windows";
	return false;
}
void Speech_Free( SpeechJob *job ) { delete job; }
void Speech_Voices( std::vector< std::string > & ) {}

#endif
