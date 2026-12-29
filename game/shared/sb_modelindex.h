//=============================================================================//
//
// Purpose: every installed model, for the hl2sb spawn menu (both DLLs). The
// client names a model by a key, the server looks the key up in its own list:
// a path never comes over the network.
//
//=============================================================================//

#ifndef SB_MODELINDEX_H
#define SB_MODELINDEX_H

#include "filesystem.h"
#include "studio.h"
#include "tier1/checksum_crc.h"
#include "tier1/utldict.h"
#include "tier1/utlmap.h"
#include "tier1/utlstring.h"
#include "tier1/utlvector.h"

class CSandboxModelIndex
{
public:
	CSandboxModelIndex() : m_Keys( DefLessFunc( unsigned int ) ), m_Names( k_eDictCompareTypeCaseInsensitive ), m_bBuilt( false ) {}

	// scanned once: what is mounted does not change while the game runs.
	// Opening every model takes too long (a game's VPKs: many seconds), so the
	// names alone decide for packed ones: a model with a mesh has a .vvd. Loose
	// files, which may be of any age or half a set, are looked at on disk.
	void Build()
	{
		if ( m_bBuilt )
			return;
		m_bBuilt = true;
		double start = Plat_FloatTime();
		Scan( "models" );

		CUtlDict< int, int > broken( k_eDictCompareTypeCaseInsensitive );
		CheckLoose( broken );

		int noMesh = 0;
		FOR_EACH_VEC( m_Found, i )
		{
			char vertices[MAX_PATH];
			Q_strncpy( vertices, m_Found[i].Get(), sizeof( vertices ) );
			Q_SetExtension( vertices, ".vvd", sizeof( vertices ) );
			if ( m_Names.Find( vertices ) == m_Names.InvalidIndex() )
				noMesh++;
			else if ( broken.Find( m_Found[i].Get() ) == broken.InvalidIndex() )
				m_Models.AddToTail( m_Found[i] );
		}
		m_Found.Purge();
		m_Names.Purge();
		m_Models.Sort( Compare );
		FOR_EACH_VEC( m_Models, i )
		{
			unsigned int key = Key( m_Models[i].Get() );
			if ( m_Keys.Find( key ) == m_Keys.InvalidIndex() )
				m_Keys.Insert( key, i );
		}
		DevMsg( "sandbox: %d models (%d without a mesh and %d broken left out), %.2f s\n",
				m_Models.Count(), noMesh, broken.Count(), Plat_FloatTime() - start );
	}

	int Count() { Build(); return m_Models.Count(); }
	const char *Model( int i ) { return m_Models[i].Get(); }

	static unsigned int Key( const char *pModel )
	{
		char lower[MAX_PATH];
		Q_strncpy( lower, pModel, sizeof( lower ) );
		Q_strlower( lower );
		Q_FixSlashes( lower, '/' );
		return CRC32_ProcessSingleBuffer( lower, Q_strlen( lower ) );
	}

	const char *Find( unsigned int key )
	{
		Build();
		unsigned short i = m_Keys.Find( key );
		return i == m_Keys.InvalidIndex() ? NULL : m_Models[ m_Keys[i] ].Get();
	}

private:
	static int Compare( const CUtlString *a, const CUtlString *b ) { return Q_strcmp( a->Get(), b->Get() ); }

	// every .mdl and .vvd under pFolder, packed or not
	void Scan( const char *pFolder )
	{
		CUtlVector< CUtlString > folders;
		char wild[MAX_PATH], path[MAX_PATH];
		Q_snprintf( wild, sizeof( wild ), "%s/*", pFolder );
		FileFindHandle_t fh;
		for ( const char *fn = filesystem->FindFirstEx( wild, "GAME", &fh ); fn; fn = filesystem->FindNext( fh ) )
		{
			if ( fn[0] == '.' )
				continue;
			Q_snprintf( path, sizeof( path ), "%s/%s", pFolder, fn );
			Q_strlower( path );
			if ( filesystem->FindIsDirectory( fh ) )
				folders.AddToTail( path );
			else if ( ( HasExtension( path, ".mdl" ) || HasExtension( path, ".vvd" ) ) &&
					  Q_strlen( path ) < 160 && m_Names.Find( path ) == m_Names.InvalidIndex() )
			{
				m_Names.Insert( path, 0 );
				if ( HasExtension( path, ".mdl" ) )
					m_Found.AddToTail( path );
			}
		}
		filesystem->FindClose( fh );

		// a folder turns up once for each search path it is in
		FOR_EACH_VEC( folders, i )
		{
			if ( m_Names.Find( folders[i].Get() ) != m_Names.InvalidIndex() )
				continue;
			m_Names.Insert( folders[i].Get(), 0 );
			Scan( folders[i].Get() );
		}
	}

	static bool HasExtension( const char *pPath, const char *pExtension )
	{
		int length = Q_strlen( pPath );
		return length > 4 && !Q_stricmp( pPath + length - 4, pExtension );
	}

	// the loose models of each search folder, the first of a name counting
	void CheckLoose( CUtlDict< int, int > &broken )
	{
		char paths[8192];
		filesystem->GetSearchPath( "GAME", false, paths, sizeof( paths ) );
		CUtlDict< int, int > seen( k_eDictCompareTypeCaseInsensitive );
		for ( char *p = strtok( paths, ";" ); p; p = strtok( NULL, ";" ) )
		{
			char root[MAX_PATH];
			Q_strncpy( root, p, sizeof( root ) );
			Q_StripTrailingSlash( root );
			if ( !HasExtension( root, ".vpk" ) && !HasExtension( root, ".bsp" ) )
				CheckFolder( root, "models", seen, broken );
		}
	}

	void CheckFolder( const char *pRoot, const char *pFolder, CUtlDict< int, int > &seen, CUtlDict< int, int > &broken )
	{
		CUtlVector< CUtlString > folders;
		char wild[MAX_PATH], path[MAX_PATH], full[MAX_PATH];
		Q_snprintf( wild, sizeof( wild ), "%s/%s/*", pRoot, pFolder );
		FileFindHandle_t fh;
		for ( const char *fn = filesystem->FindFirstEx( wild, NULL, &fh ); fn; fn = filesystem->FindNext( fh ) )
		{
			if ( fn[0] == '.' )
				continue;
			Q_snprintf( path, sizeof( path ), "%s/%s", pFolder, fn );
			Q_strlower( path );
			if ( filesystem->FindIsDirectory( fh ) )
				folders.AddToTail( path );
			else if ( HasExtension( path, ".mdl" ) && seen.Find( path ) == seen.InvalidIndex() )
			{
				seen.Insert( path, 0 );
				Q_snprintf( full, sizeof( full ), "%s/%s", pRoot, path );
				// its own folder first; if that fails, as the game would read it
				if ( !Check( full, NULL ) && !Check( path, "GAME" ) )
					broken.Insert( path, 0 );
			}
		}
		filesystem->FindClose( fh );
		FOR_EACH_VEC( folders, i )
		{
			CheckFolder( pRoot, folders[i].Get(), seen, broken );
		}
	}

	// false: it would not load or draw. A model without a mesh is fine here.
	static bool Check( const char *pModel, const char *pPathID )
	{
		studiohdr_t header;
		FileHandle_t file = filesystem->Open( pModel, "rb", pPathID );
		if ( !file )
			return false;
		int read = filesystem->Read( &header, sizeof( header ), file );
		filesystem->Close( file );
		if ( read != sizeof( header ) || header.id != MAKEID( 'I', 'D', 'S', 'T' ) ||
			 header.version < 44 || header.version > STUDIO_VERSION )
			return false;
		if ( !header.numbodyparts )
			return true;

		// the vertices have to be this model's own
		char vertices[MAX_PATH];
		Q_strncpy( vertices, pModel, sizeof( vertices ) );
		Q_SetExtension( vertices, ".vvd", sizeof( vertices ) );
		int head[3];
		file = filesystem->Open( vertices, "rb", pPathID );
		if ( !file )
			return false;
		read = filesystem->Read( head, sizeof( head ), file );
		filesystem->Close( file );
		return read == sizeof( head ) && head[2] == header.checksum;
	}

	CUtlVector< CUtlString > m_Models, m_Found;
	CUtlMap< unsigned int, int > m_Keys;
	CUtlDict< int, int > m_Names;
	bool m_bBuilt;
};

static CSandboxModelIndex s_Models;

//-----------------------------------------------------------------------------
// Lua: sbox.Models, sbox.ModelKey, sbox.FindModel
//-----------------------------------------------------------------------------
// sbox.Models() -> { path, ... }, sorted
static int sbox_Models( lua_State *L )
{
	lua_createtable( L, s_Models.Count(), 0 );
	for ( int i = 0; i < s_Models.Count(); i++ )
	{
		lua_pushstring( L, s_Models.Model( i ) );
		lua_rawseti( L, -2, i + 1 );
	}
	return 1;
}

// sbox.ModelKey( path ) -> "m" and 8 hex digits
static int sbox_ModelKey( lua_State *L )
{
	char key[16];
	Q_snprintf( key, sizeof( key ), "m%08x", CSandboxModelIndex::Key( luaL_checkstring( L, 1 ) ) );
	lua_pushstring( L, key );
	return 1;
}

// sbox.FindModel( key ) -> the installed model with that key, or nil
static int sbox_FindModel( lua_State *L )
{
	size_t len;
	const char *p = luaL_checklstring( L, 1, &len );
	char *end = NULL;
	const char *pModel = NULL;
	if ( len == 9 && p[0] == 'm' )
	{
		unsigned long key = strtoul( p + 1, &end, 16 );
		if ( end && !*end )
			pModel = s_Models.Find( key );
	}
	if ( pModel )
		lua_pushstring( L, pModel );
	else
		lua_pushnil( L );
	return 1;
}

#endif // SB_MODELINDEX_H
