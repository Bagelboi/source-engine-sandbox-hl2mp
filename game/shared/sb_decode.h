//===========================================================================//
//
// Purpose: WAV and OGG Vorbis to 16 bit PCM. The bytes come from the network or
//          from a script, so nothing in them is trusted. Plain C++: client.dll
//          and the optional sb_extras module both compile it.
//
//===========================================================================//

#ifndef SB_DECODE_H
#define SB_DECODE_H

#ifdef _WIN32
#pragma once
#endif

#include <stddef.h>
#include <vector>

#define SB_SOUND_MAX_BYTES		( 32 * 1024 * 1024 )
#define SB_SOUND_MAX_SECONDS	600

struct SBSoundData
{
	SBSoundData() : rate( 0 ), channels( 0 ) {}
	int rate;
	int channels;
	std::vector< short > samples;	// channels side by side
	float Length() const { return rate && channels ? (float)( samples.size() / channels ) / rate : 0; }
};

// RIFF/WAVE or Ogg by its header
bool SB_LooksLikeSound( const void *data, size_t size );

// NULL, or what is wrong with it
const char *SB_DecodeSound( const void *data, size_t size, SBSoundData &out );

#endif // SB_DECODE_H
