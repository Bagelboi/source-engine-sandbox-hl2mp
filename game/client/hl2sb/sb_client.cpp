//=============================================================================//
//
// Purpose: what the hl2sb sandbox gamemode needs from the client: pictures of
// models for the spawn menu, the entity the animation tool is working on, and
// clearing what only this client has when the map is cleared.
//
// Lua here may come from a server: it gets model paths checked and names made
// safe, and nothing that reaches other files.
//
//=============================================================================//

#include "cbase.h"
#include "igamesystem.h"
#include "usermessages.h"
#include "c_gib.h"
#include "physpropclientside.h"
#include "c_te_effect_dispatch.h"
#include "tempentity.h"
#include "c_te_legacytempents.h"
#include "view_shared.h"
#include "ivrenderview.h"
#include "datacache/imdlcache.h"
#include "istudiorender.h"
#include "tier3/mdlutils.h"
#include "vtf/vtf.h"
#include "materialsystem/itexture.h"
#include "vgui/ISurface.h"
#include <vgui_controls/Controls.h>
#include "filesystem.h"
#include "tier1/checksum_crc.h"
#include "tier1/utlbuffer.h"
#include "tier1/utldict.h"
#include "lua.hpp"
#include "luamanager.h"
#include "luasrclib.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

#define SB_ICON_SIZE	128
#define SB_ICON_FOLDER	"sb_icons"

// what the pictures are drawn into, made when first needed
static CTextureReference s_IconTarget;

static int s_iAnimEntity = 0;
static int s_iAnimSerial = 0;
static int s_iAnimLayers[16];

static void MsgFunc_SBoxAnim( bf_read &msg )
{
	s_iAnimEntity = msg.ReadShort();
	for ( int i = 0; i < ARRAYSIZE( s_iAnimLayers ); i++ )
	{
		s_iAnimLayers[i] = msg.ReadShort();
	}
	s_iAnimSerial++;
}

static void MsgFunc_SBoxClean( bf_read &msg )
{
	engine->ClientCmd_Unrestricted( "r_cleardecals\n" );
	tempents->Clear();

	CUtlVector< C_BaseEntity * > doomed;
	for ( C_BaseEntity *p = ClientEntityList().FirstBaseEntity(); p; p = ClientEntityList().NextBaseEntity( p ) )
	{
		if ( dynamic_cast< C_ClientRagdoll * >( p ) || dynamic_cast< C_Gib * >( p ) )
			doomed.AddToTail( p );
	}
	FOR_EACH_VEC( doomed, i )
	{
		doomed[i]->Release();
	}
	// broken pieces go, the map's own clientside props come back
	C_PhysPropClientside::DestroyAll();
	C_PhysPropClientside::RecreateAll();
}

//-----------------------------------------------------------------------------
// Icons: a model is drawn once into a small render target, written out as a
// texture and used from there, also after a restart. One model a frame.
//-----------------------------------------------------------------------------
enum { ICON_WAITING, ICON_READY, ICON_FAILED };

// a model's vertices may not be in memory the first time: tried again this often
#define SB_ICON_TRIES	60

struct SandboxIcon_t
{
	int state;
	int texture;
	int blank;		// pictures with nothing in them
};

class CSandboxIcons : public CAutoGameSystemPerFrame
{
public:
	CSandboxIcons() : CAutoGameSystemPerFrame( "CSandboxIcons" ), m_Icons( k_eDictCompareTypeCaseInsensitive ), m_bHooked( false ) {}

	virtual void LevelInitPreEntity()
	{
		if ( !m_bHooked )
		{
			usermessages->HookMessage( "SBoxAnim", MsgFunc_SBoxAnim );
			usermessages->HookMessage( "SBoxClean", MsgFunc_SBoxClean );
			m_bHooked = true;
		}
		s_iAnimEntity = 0;
	}

	virtual void LevelShutdownPreEntity() { m_Queue.RemoveAll(); }

	SandboxIcon_t &Get( const char *pModel )
	{
		int i = m_Icons.Find( pModel );
		if ( i == m_Icons.InvalidIndex() )
		{
			SandboxIcon_t icon = { ICON_WAITING, -1, 0 };
			i = m_Icons.Insert( pModel, icon );
			char name[MAX_PATH];
			IconName( pModel, name, sizeof( name ) );
			if ( Exists( name ) )
				Load( m_Icons[i], name );
		}
		// asked again while waiting: queued again if a level change dropped it
		if ( m_Icons[i].state == ICON_WAITING && !Queued( pModel ) )
			m_Queue.AddToTail( pModel );
		return m_Icons[i];
	}

	virtual void Shutdown() { s_IconTarget.Shutdown(); }

	// this game makes no render targets of its own at start, so it is made here
	static bool IconTarget()
	{
		if ( !s_IconTarget.IsValid() )
		{
			materials->OverrideRenderTargetAllocation( true );
			s_IconTarget.Init( materials->CreateNamedRenderTargetTextureEx2(
				"_rt_SBoxIcon", SB_ICON_SIZE, SB_ICON_SIZE, RT_SIZE_OFFSCREEN, IMAGE_FORMAT_BGRA8888,
				MATERIAL_RT_DEPTH_SEPARATE, TEXTUREFLAGS_CLAMPS | TEXTUREFLAGS_CLAMPT, 0 ) );
			materials->OverrideRenderTargetAllocation( false );
		}
		return s_IconTarget.IsValid();
	}

	virtual void PostRender()
	{
		if ( !m_Queue.Count() || !engine->IsInGame() || !IconTarget() )
			return;

		CUtlString model = m_Queue[0];
		m_Queue.Remove( 0 );
		int i = m_Icons.Find( model.Get() );
		if ( i == m_Icons.InvalidIndex() )
			return;

		char name[MAX_PATH];
		IconName( model.Get(), name, sizeof( name ) );
		int result = Render( model.Get(), name );
		if ( result == ICON_READY )
			Load( m_Icons[i], name );
		else if ( result == ICON_FAILED || ++m_Icons[i].blank >= SB_ICON_TRIES )
			m_Icons[i].state = ICON_FAILED;
		else
			m_Queue.AddToTail( model );
	}

private:
	bool Queued( const char *pModel )
	{
		FOR_EACH_VEC( m_Queue, i )
		{
			if ( !Q_stricmp( m_Queue[i].Get(), pModel ) )
				return true;
		}
		return false;
	}

	// sb_icons/<file name>_<crc of the whole path>, only safe characters
	static void IconName( const char *pModel, char *pOut, int nSize )
	{
		char lower[MAX_PATH], base[64];
		Q_strncpy( lower, pModel, sizeof( lower ) );
		Q_strlower( lower );
		Q_FixSlashes( lower, '/' );
		Q_FileBase( lower, base, sizeof( base ) );
		for ( char *p = base; *p; p++ )
		{
			if ( !V_isalnum( *p ) && *p != '_' && *p != '-' )
				*p = '_';
		}
		Q_snprintf( pOut, nSize, SB_ICON_FOLDER "/%s_%08x", base, CRC32_ProcessSingleBuffer( lower, Q_strlen( lower ) ) );
	}

	static bool Exists( const char *pName )
	{
		char vtf[MAX_PATH], vmt[MAX_PATH];
		Q_snprintf( vtf, sizeof( vtf ), "materials/%s.vtf", pName );
		Q_snprintf( vmt, sizeof( vmt ), "materials/%s.vmt", pName );
		return filesystem->FileExists( vtf, "MOD" ) && filesystem->FileExists( vmt, "MOD" );
	}

	static void Load( SandboxIcon_t &icon, const char *pName )
	{
		icon.texture = vgui::surface()->CreateNewTextureID();
		vgui::surface()->DrawSetTextureFile( icon.texture, pName, true, false );
		icon.state = ICON_READY;
	}

	static bool Write( const char *pName, unsigned char *pPixels )
	{
		IVTFTexture *pVTF = CreateVTFTexture();
		const int flags = TEXTUREFLAGS_CLAMPS | TEXTUREFLAGS_CLAMPT | TEXTUREFLAGS_NOMIP | TEXTUREFLAGS_NOLOD;
		CUtlBuffer vtf;
		bool ok = pVTF->Init( SB_ICON_SIZE, SB_ICON_SIZE, 1, IMAGE_FORMAT_BGRA8888, flags, 1 );
		if ( ok )
		{
			Q_memcpy( pVTF->ImageData( 0, 0, 0 ), pPixels, SB_ICON_SIZE * SB_ICON_SIZE * 4 );
			ok = pVTF->Serialize( vtf );
		}
		DestroyVTFTexture( pVTF );
		if ( !ok )
			return false;

		char path[MAX_PATH], text[256];
		filesystem->CreateDirHierarchy( "materials/" SB_ICON_FOLDER, "MOD" );
		Q_snprintf( path, sizeof( path ), "materials/%s.vtf", pName );
		if ( !filesystem->WriteFile( path, "MOD", vtf ) )
			return false;
		Q_snprintf( text, sizeof( text ), "UnlitGeneric\n{\n\t$basetexture \"%s\"\n\t$ignorez 1\n\t$vertexcolor 1\n\t$vertexalpha 1\n}\n", pName );
		CUtlBuffer vmt( 0, 0, CUtlBuffer::TEXT_BUFFER );
		vmt.PutString( text );
		Q_snprintf( path, sizeof( path ), "materials/%s.vmt", pName );
		return filesystem->WriteFile( path, "MOD", vmt );
	}

	// ICON_WAITING: nothing was drawn, to be tried again
	static int Render( const char *pModel, const char *pName )
	{
		if ( !g_pStudioRender || !filesystem->FileExists( pModel, "GAME" ) )
			return ICON_FAILED;
		MDLHandle_t handle = mdlcache->FindMDL( pModel );
		if ( handle == MDLHANDLE_INVALID )
			return ICON_FAILED;
		studiohdr_t *pStudio = mdlcache->IsErrorModel( handle ) ? NULL : mdlcache->GetStudioHdr( handle );
		if ( !pStudio )
		{
			mdlcache->Release( handle );
			return ICON_FAILED;
		}

		// drawing a model whose vertex file is not its own crashes, and some
		// installed ones are like that (the citizen medics): those stay text
		vertexFileHeader_t *pVertices = mdlcache->GetVertexData( handle );
		if ( pStudio->numbodyparts && ( !pVertices || pVertices->checksum != pStudio->checksum ) )
		{
			mdlcache->Release( handle );
			return ICON_FAILED;
		}

		// people stand in their idle pose rather than the reference one
		int sequence = 0;
		{
			CStudioHdr hdr( pStudio, mdlcache );
			static const char *idles[] = { "idle_subtle", "idle_all_01", "idle_all", "idle", "idle1", "idle_angry" };
			for ( int i = 0; i < ARRAYSIZE( idles ) && !sequence; i++ )
			{
				for ( int s = 0; s < hdr.GetNumSeq(); s++ )
				{
					if ( !Q_stricmp( hdr.pSeqdesc( s ).pszLabel(), idles[i] ) )
					{
						sequence = s;
						break;
					}
				}
			}
		}

		Vector mins, maxs;
		GetMDLBoundingBox( &mins, &maxs, handle, sequence );
		if ( ( maxs - mins ).Length() < 1.0f )
		{
			mins = pStudio->hull_min;
			maxs = pStudio->hull_max;
		}
		Vector center = ( mins + maxs ) * 0.5f;
		float radius = MAX( ( maxs - mins ).Length() * 0.5f, 1.0f );

		// from the front, a bit from the side and above: models face +x
		CViewSetup view;
		view.x = view.y = 0;
		view.width = view.height = SB_ICON_SIZE;
		view.m_bOrtho = false;
		view.fov = 30;
		view.angles.Init( 18, 215, 0 );
		Vector forward;
		AngleVectors( view.angles, &forward );
		float distance = radius / sin( DEG2RAD( view.fov * 0.5f ) ) * 0.92f;
		view.origin = center - forward * distance;
		view.zNear = 1;
		view.zFar = distance + radius * 4;
		view.m_flAspectRatio = 1.0f;

		CUtlMemory< unsigned char > pixels( 0, SB_ICON_SIZE * SB_ICON_SIZE * 4 );
		{
			CMatRenderContextPtr pRenderContext( materials );
			pRenderContext->ClearColor4ub( 52, 58, 70, 255 );

			Frustum frustum;
			render->Push3DView( view, VIEW_CLEAR_COLOR | VIEW_CLEAR_DEPTH, s_IconTarget, frustum );

			pRenderContext->BindLocalCubemap( NULL );
			pRenderContext->SetLightingOrigin( center );
			pRenderContext->SetAmbientLight( 0.5, 0.5, 0.5 );
			// +x, -x, +y, -y, above, below
			Vector cube[6] =
			{
				Vector( 0.8, 0.8, 0.8 ), Vector( 0.25, 0.25, 0.25 ), Vector( 0.35, 0.35, 0.35 ),
				Vector( 0.6, 0.6, 0.6 ), Vector( 0.9, 0.9, 0.9 ), Vector( 0.2, 0.2, 0.2 )
			};
			g_pStudioRender->SetAmbientLightColors( cube );
			g_pStudioRender->SetLocalLights( 0, NULL );

			// faces are not flexed and nothing is skinned by the CPU: that code
			// in this build of the renderer crashes on some models
			StudioRenderConfig_t config, pictures;
			g_pStudioRender->GetCurrentConfig( config );
			pictures = config;
			pictures.bFlex = false;
			pictures.bNoSoftware = true;
			g_pStudioRender->UpdateConfig( pictures );

			modelrender->SuppressEngineLighting( true );
			float color[3] = { 1.0f, 1.0f, 1.0f };
			render->SetColorModulation( color );
			render->SetBlend( 1.0f );

			{
				CMDL mdl;
				mdl.SetMDL( handle );
				mdl.m_nSequence = sequence;
				mdl.m_flPlaybackRate = 0;
				matrix3x4_t root;
				SetIdentityMatrix( root );
				mdl.Draw( root );
			}

			modelrender->SuppressEngineLighting( false );
			pRenderContext->Flush();
			pRenderContext->ReadPixels( 0, 0, SB_ICON_SIZE, SB_ICON_SIZE, pixels.Base(), IMAGE_FORMAT_BGRA8888 );
			g_pStudioRender->UpdateConfig( config );
			render->PopView( frustum );
		}
		mdlcache->Release( handle );

		bool drawn = false;
		for ( int i = 0; i < SB_ICON_SIZE * SB_ICON_SIZE * 4; i += 4 )
		{
			drawn = drawn || pixels[i] != pixels[0] || pixels[i + 1] != pixels[1] || pixels[i + 2] != pixels[2];
			pixels[i + 3] = 255;
		}
		if ( !drawn )
			return ICON_WAITING;
		return Write( pName, pixels.Base() ) ? ICON_READY : ICON_FAILED;
	}

	CUtlDict< SandboxIcon_t, int > m_Icons;
	CUtlVector< CUtlString > m_Queue;
	bool m_bHooked;
};

static CSandboxIcons s_Icons;

//-----------------------------------------------------------------------------
// Lua: sbox
//-----------------------------------------------------------------------------
static const char *CheckModel( lua_State *L, int narg )
{
	size_t len;
	const char *p = luaL_checklstring( L, narg, &len );
	luaL_argcheck( L, len > 11 && len < 200 && !Q_strnicmp( p, "models/", 7 ) && !Q_stricmp( p + len - 4, ".mdl" ) &&
				   !Q_strstr( p, ".." ) && !Q_strstr( p, ":" ) && !Q_strstr( p, "\\" ), narg, "not a model path" );
	return p;
}

static const char *IconStateName( int state )
{
	return state == ICON_READY ? "ready" : state == ICON_FAILED ? "failed" : "waiting";
}

// sbox.IconState( model ): asks for the picture, "waiting", "ready" or "failed"
static int sbox_IconState( lua_State *L )
{
	lua_pushstring( L, IconStateName( s_Icons.Get( CheckModel( L, 1 ) ).state ) );
	return 1;
}

// sbox.DrawModelIcon( model, x, y, size ), in a panel's Paint
static int sbox_DrawModelIcon( lua_State *L )
{
	SandboxIcon_t &icon = s_Icons.Get( CheckModel( L, 1 ) );
	int x = luaL_checkint( L, 2 ), y = luaL_checkint( L, 3 ), size = luaL_checkint( L, 4 );
	if ( icon.state == ICON_READY )
	{
		vgui::surface()->DrawSetColor( 255, 255, 255, 255 );
		vgui::surface()->DrawSetTexture( icon.texture );
		vgui::surface()->DrawTexturedRect( x, y, x + size, y + size );
	}
	lua_pushstring( L, IconStateName( icon.state ) );
	return 1;
}

// the entity the animation tool chose, a number that changes with a new choice,
// and what played on its layers then
static int sbox_AnimTarget( lua_State *L )
{
	lua_pushinteger( L, s_iAnimEntity );
	lua_pushinteger( L, s_iAnimSerial );
	lua_createtable( L, ARRAYSIZE( s_iAnimLayers ), 0 );
	for ( int i = 0; i < ARRAYSIZE( s_iAnimLayers ); i++ )
	{
		lua_pushinteger( L, s_iAnimLayers[i] );
		lua_rawseti( L, -2, i + 1 );
	}
	return 3;
}

// sbox.Sequences( entindex ) -> model name, { { name =, gesture = }, ... } read
// from the client's own model, or nothing while it is not there
static int sbox_Sequences( lua_State *L )
{
	int index = luaL_checkint( L, 1 );
	C_BaseEntity *pEntity = index > 0 && index < MAX_EDICTS ? ClientEntityList().GetBaseEntity( index ) : NULL;
	C_BaseAnimating *pAnimating = pEntity ? pEntity->GetBaseAnimating() : NULL;
	CStudioHdr *pHdr = pAnimating ? pAnimating->GetModelPtr() : NULL;
	if ( !pHdr || !pHdr->SequencesAvailable() )
		return 0;

	lua_pushstring( L, modelinfo->GetModelName( pAnimating->GetModel() ) );
	lua_createtable( L, pHdr->GetNumSeq(), 0 );
	for ( int i = 0; i < pHdr->GetNumSeq(); i++ )
	{
		mstudioseqdesc_t &desc = pHdr->pSeqdesc( i );
		lua_createtable( L, 0, 2 );
		lua_pushstring( L, desc.pszLabel() );
		lua_setfield( L, -2, "name" );
		lua_pushboolean( L, ( desc.flags & STUDIO_DELTA ) != 0 );
		lua_setfield( L, -2, "gesture" );
		lua_rawseti( L, -2, i + 1 );
	}
	return 2;
}

static const luaL_Reg sboxlib[] =
{
	{ "AnimTarget", sbox_AnimTarget },
	{ "DrawModelIcon", sbox_DrawModelIcon },
	{ "IconState", sbox_IconState },
	{ "Sequences", sbox_Sequences },
	{ NULL, NULL }
};

LUALIB_API int luaopen_sbox( lua_State *L )
{
	luaL_register( L, "sbox", sboxlib );
	return 1;
}
