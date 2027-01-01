//===========================================================================//
//
// Purpose: see mic.h
//
//===========================================================================//

#include "mic.h"

#ifdef _WIN32
#include <windows.h>
#include <mmsystem.h>
#else
#include <SDL.h>
#endif
#include <string.h>

#define MIC_RATE		16000
#define MIC_LIMIT		( MIC_RATE * 2 * SB_MIC_MAX_SECONDS )

static std::string s_Samples;

static void MakeWav( std::string &wav )
{
	unsigned int bytes = (unsigned int)s_Samples.size();
	unsigned int values[] = { bytes + 36, 16, 1 | ( 1 << 16 ), MIC_RATE, MIC_RATE * 2, 2 | ( 16 << 16 ), bytes };
	wav.assign( "RIFF" );
	wav.append( (const char *)&values[0], 4 );
	wav.append( "WAVEfmt " );
	wav.append( (const char *)&values[1], 20 );
	wav.append( "data" );
	wav.append( (const char *)&values[6], 4 );
	wav.append( s_Samples );
}

#ifdef _WIN32

#define MIC_BUFFERS		16
#define MIC_BUFFER		( MIC_RATE / 4 * 2 )		// a quarter of a second

static HWAVEIN s_hMic;
static WAVEHDR s_Headers[MIC_BUFFERS];
static char s_Data[MIC_BUFFERS][MIC_BUFFER];
static int s_iNext;		// the oldest buffer given to the device

bool Mic_Available() { return waveInGetNumDevs() > 0; }
bool Mic_Recording() { return s_hMic != NULL; }

// takes what is in finished buffers, in order, and gives them back
static void Collect( bool bAgain )
{
	for ( int i = 0; i < MIC_BUFFERS; i++ )
	{
		WAVEHDR &header = s_Headers[s_iNext];
		if ( !( header.dwFlags & WHDR_DONE ) )
			return;
		size_t room = MIC_LIMIT - s_Samples.size();
		s_Samples.append( header.lpData, header.dwBytesRecorded < room ? header.dwBytesRecorded : room );
		header.dwFlags &= ~WHDR_DONE;
		if ( bAgain && s_Samples.size() < MIC_LIMIT )
			waveInAddBuffer( s_hMic, &header, sizeof( header ) );
		s_iNext = ( s_iNext + 1 ) % MIC_BUFFERS;
	}
}

static void Close()
{
	waveInReset( s_hMic );		// hands every buffer back
	Collect( false );
	for ( int i = 0; i < MIC_BUFFERS; i++ )
		waveInUnprepareHeader( s_hMic, &s_Headers[i], sizeof( WAVEHDR ) );
	waveInClose( s_hMic );
	s_hMic = NULL;
}

const char *Mic_Start()
{
	if ( s_hMic )
		return "already recording";
	WAVEFORMATEX format;
	memset( &format, 0, sizeof( format ) );
	format.wFormatTag = WAVE_FORMAT_PCM;
	format.nChannels = 1;
	format.nSamplesPerSec = MIC_RATE;
	format.wBitsPerSample = 16;
	format.nBlockAlign = 2;
	format.nAvgBytesPerSec = MIC_RATE * 2;
	if ( waveInOpen( &s_hMic, WAVE_MAPPER, &format, 0, 0, CALLBACK_NULL ) != MMSYSERR_NOERROR )
	{
		s_hMic = NULL;
		return "no microphone could be opened";
	}
	s_Samples.clear();
	s_iNext = 0;
	bool ok = true;
	for ( int i = 0; i < MIC_BUFFERS; i++ )
	{
		memset( &s_Headers[i], 0, sizeof( WAVEHDR ) );
		s_Headers[i].lpData = s_Data[i];
		s_Headers[i].dwBufferLength = MIC_BUFFER;
		ok = ok && waveInPrepareHeader( s_hMic, &s_Headers[i], sizeof( WAVEHDR ) ) == MMSYSERR_NOERROR &&
			 waveInAddBuffer( s_hMic, &s_Headers[i], sizeof( WAVEHDR ) ) == MMSYSERR_NOERROR;
	}
	if ( !ok || waveInStart( s_hMic ) != MMSYSERR_NOERROR )
	{
		Close();
		return "the microphone would not start";
	}
	return NULL;
}

void Mic_Frame()
{
	if ( s_hMic )
		Collect( true );
}

bool Mic_Stop( std::string &wav )
{
	if ( !s_hMic )
		return false;
	waveInStop( s_hMic );
	Close();
	if ( s_Samples.empty() )
		return false;
	MakeWav( wav );
	s_Samples.clear();
	return true;
}

#else // !_WIN32

static SDL_AudioDeviceID s_Mic;

// SDL counts: the game's own use of it is not touched
static bool Ready()
{
	static int s_nReady = -1;
	if ( s_nReady < 0 )
		s_nReady = SDL_InitSubSystem( SDL_INIT_AUDIO ) == 0;
	return s_nReady != 0;
}

bool Mic_Available() { return Ready() && SDL_GetNumAudioDevices( 1 ) > 0; }
bool Mic_Recording() { return s_Mic != 0; }

static void Collect()
{
	char buffer[4096];
	while ( Uint32 got = SDL_DequeueAudio( s_Mic, buffer, sizeof( buffer ) ) )
	{
		size_t room = MIC_LIMIT - s_Samples.size();
		s_Samples.append( buffer, got < room ? got : room );
	}
}

const char *Mic_Start()
{
	if ( s_Mic )
		return "already recording";
	SDL_AudioSpec wanted, got;
	memset( &wanted, 0, sizeof( wanted ) );
	wanted.freq = MIC_RATE;
	wanted.format = AUDIO_S16LSB;
	wanted.channels = 1;
	wanted.samples = 1024;
	// no changes allowed: SDL converts from what the device has
	s_Mic = Ready() ? SDL_OpenAudioDevice( NULL, 1, &wanted, &got, 0 ) : 0;
	if ( !s_Mic )
		return "no microphone could be opened";
	s_Samples.clear();
	SDL_PauseAudioDevice( s_Mic, 0 );
	return NULL;
}

void Mic_Frame()
{
	if ( s_Mic )
		Collect();
}

bool Mic_Stop( std::string &wav )
{
	if ( !s_Mic )
		return false;
	SDL_PauseAudioDevice( s_Mic, 1 );
	Collect();
	SDL_CloseAudioDevice( s_Mic );
	s_Mic = 0;
	if ( s_Samples.empty() )
		return false;
	MakeWav( wav );
	s_Samples.clear();
	return true;
}

#endif
