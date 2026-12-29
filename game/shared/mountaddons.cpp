//===========================================================================//
//
// Purpose: Adds each folder in addons to the search paths (from HL2: Sandbox).
//          An addon holds the same folders as the game: lua, models, materials,
//          sound.
//
//===========================================================================//

#include "cbase.h"
#include "filesystem.h"
#include "mountaddons.h"
#include "luamanager.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

void MountAddons( void )
{
#ifdef CLIENT_DLL
	const char *gamePath = engine->GetGameDirectory();
#else
	char gamePath[ MAX_PATH ];
	engine->GetGameDir( gamePath, sizeof( gamePath ) );
#endif

	FileFindHandle_t fh;
	for ( const char *fn = g_pFullFileSystem->FindFirstEx( LUA_PATH_ADDONS "\\*", "MOD", &fh ); fn; fn = g_pFullFileSystem->FindNext( fh ) )
	{
		if ( fn[0] == '.' || !g_pFullFileSystem->FindIsDirectory( fh ) )
			continue;

		// absolute, the filesystem would take a relative path from the working directory
		char path[ MAX_PATH ];
		Q_snprintf( path, sizeof( path ), "%s\\" LUA_PATH_ADDONS "\\%s", gamePath, fn );
		filesystem->AddSearchPath( path, "MOD", PATH_ADD_TO_TAIL );
		filesystem->AddSearchPath( path, "GAME", PATH_ADD_TO_TAIL );
#ifndef CLIENT_DLL
		Msg( "Mounting addon \"%s\"...\n", fn );
#endif
	}
	g_pFullFileSystem->FindClose( fh );
}
