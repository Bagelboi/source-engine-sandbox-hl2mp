//===========================================================================//
//
// Purpose: The Lua debug log, <game dir>/lua_debug.log. Scripts cannot choose
//          the name or the place.
//
//          Uses nothing from the engine and no precompiled header.
//
//===========================================================================//

#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#include <time.h>
#include <sys/stat.h>
#endif
#include "lualog.h"

#define LUALOG_NAME			"lua_debug.log"
#define LUALOG_OLD_NAME		"lua_debug.log.old"
#define LUALOG_MAX_SIZE		( 4 * 1024 * 1024 )	// then it becomes .old
#define LUALOG_MAX_LINE		2048

static char s_szPath[ 512 ];
static char s_szOldPath[ 512 ];

void lualog_SetDirectory( const char *pGameDir )
{
	snprintf( s_szPath, sizeof( s_szPath ), "%s/" LUALOG_NAME, pGameDir );
	snprintf( s_szOldPath, sizeof( s_szOldPath ), "%s/" LUALOG_OLD_NAME, pGameDir );
}

static void AppendLine( const char *pLine, int length )
{
#ifdef _WIN32
	WIN32_FILE_ATTRIBUTE_DATA info;
	if ( GetFileAttributesExA( s_szPath, GetFileExInfoStandard, &info ) && ( info.nFileSizeHigh || info.nFileSizeLow > LUALOG_MAX_SIZE ) )
		MoveFileExA( s_szPath, s_szOldPath, MOVEFILE_REPLACE_EXISTING );

	// FILE_APPEND_DATA: every write goes to the end, whoever else has written
	HANDLE file = CreateFileA( s_szPath, FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
		NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL );
	if ( file == INVALID_HANDLE_VALUE )
		return;
	DWORD written;
	WriteFile( file, pLine, length, &written, NULL );
	CloseHandle( file );
#else
	struct stat info;
	if ( stat( s_szPath, &info ) == 0 && info.st_size > LUALOG_MAX_SIZE )
		rename( s_szPath, s_szOldPath );

	FILE *file = fopen( s_szPath, "ab" );
	if ( !file )
		return;
	fwrite( pLine, 1, length, file );
	fclose( file );
#endif
}

void lualog_Write( const char *pTag, const char *pText )
{
	if ( !s_szPath[0] )
		return;

	char stamp[ 32 ];
#ifdef _WIN32
	SYSTEMTIME t;
	GetLocalTime( &t );
	snprintf( stamp, sizeof( stamp ), "%04d-%02d-%02d %02d:%02d:%02d.%03d",
		t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond, t.wMilliseconds );
#else
	time_t now = time( NULL );
	strftime( stamp, sizeof( stamp ), "%Y-%m-%d %H:%M:%S", localtime( &now ) );
#endif

	do
	{
		char line[ LUALOG_MAX_LINE ];
		int used = snprintf( line, sizeof( line ), "%s [%s] ", stamp, pTag );
		for ( ; *pText && *pText != '\n'; ++pText )
		{
			if ( *pText != '\r' && used < (int)sizeof( line ) - 2 )
				line[ used++ ] = ( (unsigned char)*pText < 32 && *pText != '\t' ) ? '?' : *pText;
		}
		line[ used++ ] = '\r';
		line[ used++ ] = '\n';
		AppendLine( line, used );

		if ( *pText == '\n' )
			++pText;
	}
	while ( *pText );
}
