//===========================================================================//
//
// Purpose: Which files a client Lua state may open. A server can supply the Lua
//          a client runs, so this is a security boundary. It works on the text
//          of the path only and refuses anything it does not fully understand.
//
//          Uses nothing from the engine and no precompiled header.
//
//===========================================================================//

#include <string.h>
#include "luasandbox.h"

#define SANDBOX_MAX_PATH	260
#define SANDBOX_MAX_DEPTH	64

static char s_szRoot[ SANDBOX_MAX_PATH ];

static char LowerChar( char c )
{
	return ( c >= 'A' && c <= 'Z' ) ? c - 'A' + 'a' : c;
}

static bool StartsWithNoCase( const char *s, const char *prefix )
{
	for ( ; *prefix; ++s, ++prefix )
	{
		if ( LowerChar( *s ) != LowerChar( *prefix ) )
			return false;
	}
	return true;
}

static bool HasDriveLetter( const char *s )
{
	return LowerChar( s[0] ) >= 'a' && LowerChar( s[0] ) <= 'z' && s[1] == ':';
}

// "con", "com1.lua" and friends name devices, not files.
static bool IsDeviceName( const char *s, size_t len )
{
	size_t stem = 0;
	while ( stem < len && s[stem] != '.' )
		++stem;
	while ( stem > 0 && s[stem - 1] == ' ' )
		--stem;

	static const char *names[] = { "con", "prn", "aux", "nul" };
	if ( stem == 3 )
	{
		for ( int i = 0; i < 4; ++i )
		{
			if ( StartsWithNoCase( s, names[i] ) )
				return true;
		}
	}
	return stem == 4 && ( StartsWithNoCase( s, "com" ) || StartsWithNoCase( s, "lpt" ) ) && s[3] >= '0' && s[3] <= '9';
}

// Turns "X:\a\b\..\c" or "X:/a//./c" into "X:\a\c". Refuses UNC and device paths,
// drive-relative paths, streams, wildcards, names Windows would silently alter
// (trailing dot or space) and ".." above the drive.
static bool NormalisePath( const char *in, char *out, size_t size )
{
	size_t length = strlen( in );
	if ( length < 3 || length >= SANDBOX_MAX_PATH || size < SANDBOX_MAX_PATH )
		return false;
	if ( !HasDriveLetter( in ) || ( in[2] != '\\' && in[2] != '/' ) )
		return false;

	size_t ends[ SANDBOX_MAX_DEPTH ];
	int depth = 0;
	size_t used = 2;
	out[0] = in[0];
	out[1] = ':';

	const char *p = in + 3;
	while ( *p )
	{
		size_t n = 0;
		while ( p[n] && p[n] != '\\' && p[n] != '/' )
		{
			unsigned char c = (unsigned char)p[n];
			if ( c < 32 || strchr( ":*?\"<>|", c ) )
				return false;
			++n;
		}

		if ( n == 2 && p[0] == '.' && p[1] == '.' )
		{
			if ( depth == 0 )
				return false;
			used = ends[ --depth ];
		}
		else if ( n != 0 && !( n == 1 && p[0] == '.' ) )
		{
			if ( p[n - 1] == '.' || p[n - 1] == ' ' || IsDeviceName( p, n ) )
				return false;
			if ( depth == SANDBOX_MAX_DEPTH || used + n + 2 > size )
				return false;
			ends[ depth++ ] = used;
			out[ used++ ] = '\\';
			memcpy( out + used, p, n );
			used += n;
		}

		p += n;
		if ( *p )
			++p;
	}

	out[ used ] = '\0';
	return true;
}

void luasrc_SetSandboxRoot( const char *pGameDir )
{
	if ( !NormalisePath( pGameDir, s_szRoot, sizeof( s_szRoot ) ) )
		s_szRoot[0] = '\0';
}

int luasrc_SandboxFilter( const char *filename, char *resolved, size_t size )
{
	if ( !s_szRoot[0] || !filename || !filename[0] )
		return 0;

	char full[ SANDBOX_MAX_PATH * 2 ];
	if ( HasDriveLetter( filename ) )
	{
		if ( strlen( filename ) >= sizeof( full ) )
			return 0;
		strcpy( full, filename );
	}
	else
	{
		// rooted ("\x"), UNC ("\\host\x") and device ("\\?\x") paths
		if ( filename[0] == '\\' || filename[0] == '/' )
			return 0;
		if ( strlen( s_szRoot ) + 1 + strlen( filename ) >= sizeof( full ) )
			return 0;
		strcpy( full, s_szRoot );
		strcat( full, "\\" );
		strcat( full, filename );
	}

	if ( !NormalisePath( full, resolved, size ) )
		return 0;

	size_t rootLength = strlen( s_szRoot );
	if ( !StartsWithNoCase( resolved, s_szRoot ) )
		return 0;
	const char *rest = resolved + rootLength;
	if ( !StartsWithNoCase( rest, "\\lua\\" ) && !StartsWithNoCase( rest, "\\gamemodes\\" ) )
	{
		// addons\<name>\lua\ and nothing else of an addon
		if ( !StartsWithNoCase( rest, "\\addons\\" ) )
			return 0;
		const char *addon = strchr( rest + 8, '\\' );
		if ( !addon || !StartsWithNoCase( addon, "\\lua\\" ) )
			return 0;
	}

	size_t length = strlen( resolved );
	return length > 4 && StartsWithNoCase( resolved + length - 4, ".lua" );
}
