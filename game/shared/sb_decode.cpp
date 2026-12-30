//===========================================================================//
//
// Purpose: see sb_decode.h. No engine headers here.
//
//===========================================================================//

#ifdef SB_HAVE_VORBIS
#define OV_EXCLUDE_STATIC_CALLBACKS
#include <vorbis/vorbisfile.h>
#endif

#include <stdio.h>
#include <string.h>

#include "sb_decode.h"

// holes in a damaged stream that are skipped before it is given up
#define SB_OGG_MAX_HOLES	64

static unsigned int Read32( const unsigned char *p ) { return p[0] | ( p[1] << 8 ) | ( p[2] << 16 ) | ( (unsigned int)p[3] << 24 ); }
static unsigned int Read16( const unsigned char *p ) { return p[0] | ( p[1] << 8 ); }

static const char *DecodeWav( const unsigned char *data, size_t size, SBSoundData &out )
{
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
			out.rate = (int)Read32( chunk + 4 );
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
			if ( count / out.channels > (size_t)SB_SOUND_MAX_SECONDS * out.rate )
				return "the sound is too long";
			out.samples.resize( count );
			for ( size_t i = 0; i < count; i++ )
				out.samples[i] = bits == 16 ? (short)Read16( chunk + i * 2 ) : (short)( ( chunk[i] - 128 ) << 8 );
			return count ? NULL : "an empty sound";
		}
		// so pos cannot run past the end or wrap
		if ( length > left )
			break;
		pos += 8 + length + ( length & 1 );
	}
	return "a broken WAV file";
}

#ifdef SB_HAVE_VORBIS
struct MemoryFile
{
	const unsigned char *data;
	size_t size;
	size_t pos;
};

static size_t MemoryRead( void *out, size_t size, size_t count, void *source )
{
	MemoryFile *file = (MemoryFile *)source;
	size_t want = size * count;
	if ( want > file->size - file->pos )
		want = file->size - file->pos;
	memcpy( out, file->data + file->pos, want );
	file->pos += want;
	return size ? want / size : 0;
}

static int MemorySeek( void *source, ogg_int64_t offset, int whence )
{
	MemoryFile *file = (MemoryFile *)source;
	ogg_int64_t base = whence == SEEK_CUR ? (ogg_int64_t)file->pos : whence == SEEK_END ? (ogg_int64_t)file->size : 0;
	// compared without adding, which a wild offset would overflow
	if ( offset < -base || offset > (ogg_int64_t)file->size - base )
		return -1;
	file->pos = (size_t)( base + offset );
	return 0;
}

static long MemoryTell( void *source ) { return (long)( (MemoryFile *)source )->pos; }
#endif

static const char *DecodeOgg( const unsigned char *data, size_t size, SBSoundData &out )
{
#ifdef SB_HAVE_VORBIS
	MemoryFile memory = { data, size, 0 };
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
	size_t limit = error ? 0 : (size_t)SB_SOUND_MAX_SECONDS * out.rate * out.channels;
	int holes = 0;
	while ( !error )
	{
		char buffer[4096];
		int section = 0;
		long got = ov_read( &vorbis, buffer, sizeof( buffer ), 0, 2, 1, &section );
		if ( got == 0 )
			break;
		if ( got == OV_HOLE && ++holes <= SB_OGG_MAX_HOLES )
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

static bool IsWav( const unsigned char *p, size_t size )
{
	return size > 44 && !memcmp( p, "RIFF", 4 ) && !memcmp( p + 8, "WAVE", 4 );
}

static bool IsOgg( const unsigned char *p, size_t size )
{
	return size > 27 && !memcmp( p, "OggS", 4 );
}

bool SB_LooksLikeSound( const void *data, size_t size )
{
	return IsWav( (const unsigned char *)data, size ) || IsOgg( (const unsigned char *)data, size );
}

// the header decides, not a name or what a server said it is
const char *SB_DecodeSound( const void *data, size_t size, SBSoundData &out )
{
	const unsigned char *p = (const unsigned char *)data;
	if ( size > SB_SOUND_MAX_BYTES )
		return "the file is too large";
	if ( IsWav( p, size ) )
		return DecodeWav( p, size, out );
	if ( IsOgg( p, size ) )
		return DecodeOgg( p, size, out );
	return "not a WAV or OGG file";
}
