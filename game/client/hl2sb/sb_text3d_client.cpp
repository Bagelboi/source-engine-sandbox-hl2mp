//===========================================================================//
//
// Purpose: drawing with vgui's surface in the world.
//          cam.Start3D2D( pos, ang, scale ) / cam.End3D2D(), as in Garry's Mod,
//          inside the PostDrawTranslucentRenderables hook; and the client side
//          of sb_text3d, which draws the same way.
//
//          The surface has no public call to start drawing in the world, only
//          DrawPanelIn3DSpace. That is used once on an empty panel, which leaves
//          the surface ready with no offset; then the model matrix is ours.
//
//===========================================================================//

#include "cbase.h"
#include <vgui/ISurface.h>
#include <vgui/ILocalize.h>
#include <vgui_controls/Controls.h>
#include <vgui_controls/Panel.h>
#include <VGuiMatSurface/IMatSystemSurface.h>
#include "materialsystem/imaterialsystem.h"
#include "view.h"
#include "viewrender.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "mathlib/lvector.h"
#include "sb_text3d_shared.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

static bool s_bInPass;		// inside the hook or the texts
static bool s_bDrawing;		// between start and end
static vgui::Panel *s_pEmpty;
static Vector s_ToneMapping;

// x and y are the world directions of one pixel to the right and down
static void Begin3D2D( const Vector &pos, const Vector &x, const Vector &y, const Vector &normal )
{
	if ( !s_pEmpty )
	{
		s_pEmpty = new vgui::Panel( NULL, "SB3D2D" );
		s_pEmpty->SetSize( 4, 4 );
		s_pEmpty->SetPaintBackgroundEnabled( false );
		s_pEmpty->SetPaintBorderEnabled( false );
		s_pEmpty->SetMouseInputEnabled( false );
		s_pEmpty->SetKeyBoardInputEnabled( false );
	}
	VMatrix matrix;
	matrix.Identity();
	g_pMatSystemSurface->DrawPanelIn3DSpace( s_pEmpty->GetVPanel(), matrix, 4096, 4096, 1, 1 );

	matrix.SetBasisVectors( x, y, normal );
	matrix.SetTranslation( pos );

	CMatRenderContextPtr pRenderContext( materials );
	pRenderContext->MatrixMode( MATERIAL_MODEL );
	pRenderContext->PushMatrix();
	pRenderContext->LoadMatrix( matrix );
	// the colours as given, not as the scene's exposure would make them
	s_ToneMapping = pRenderContext->GetToneMappingScaleLinear();
	pRenderContext->SetToneMappingScaleLinear( Vector( 1, 1, 1 ) );
	// walls hide it
	pRenderContext->OverrideDepthEnable( true, false );
	g_pMatSystemSurface->DisableClipping( true );
	s_bDrawing = true;
}

static void End3D2D()
{
	if ( !s_bDrawing )
		return;
	vgui::surface()->DrawFlushText();
	CMatRenderContextPtr pRenderContext( materials );
	pRenderContext->OverrideDepthEnable( false, true );
	pRenderContext->SetToneMappingScaleLinear( s_ToneMapping );
	pRenderContext->MatrixMode( MATERIAL_MODEL );
	pRenderContext->PopMatrix();
	s_bDrawing = false;
}

// the way a text faces, as an angle whose forward is out of its front
static QAngle FaceViewer( const Vector &pos, bool bUpright )
{
	Vector normal = MainViewOrigin() - pos;
	if ( bUpright )
		normal.z = 0;
	if ( normal.LengthSqr() < 1.0f )
		normal = -MainViewForward();
	QAngle angle;
	VectorAngles( normal, angle );
	return angle;
}

// Start3D2D's angle for a text that faces this way: forward along the text,
// right down it
static QAngle PlaneAngle( const QAngle &face )
{
	Vector normal, right, up;
	AngleVectors( face, &normal, &right, &up );
	Vector x = CrossProduct( up, normal );
	matrix3x4_t matrix;
	MatrixSetColumn( x, 0, matrix );
	MatrixSetColumn( up, 1, matrix );		// left is the opposite of down
	MatrixSetColumn( normal, 2, matrix );
	MatrixSetColumn( vec3_origin, 3, matrix );
	QAngle angle;
	MatrixAngles( matrix, angle );
	return angle;
}

//-----------------------------------------------------------------------------
// Lua: cam
//-----------------------------------------------------------------------------
static int cam_Start3D2D( lua_State *L )
{
	Vector pos = luaL_checkvector( L, 1 );
	QAngle angle = luaL_checkangle( L, 2 );
	float scale = (float)luaL_checknumber( L, 3 );
	if ( !s_bInPass )
		return luaL_error( L, "cam.Start3D2D only works in the PostDrawTranslucentRenderables hook" );
	if ( s_bDrawing )
		return luaL_error( L, "cam.Start3D2D twice without cam.End3D2D" );
	luaL_argcheck( L, pos.IsValid() && angle.IsValid(), 1, "not a position and angle" );
	luaL_argcheck( L, scale > 0.0001f && scale < 1000.0f, 3, "out of range" );
	Vector forward, right, up;
	AngleVectors( angle, &forward, &right, &up );
	Begin3D2D( pos, forward * scale, right * scale, up );
	return 0;
}

static int cam_End3D2D( lua_State *L )
{
	End3D2D();
	return 0;
}

// cam.AngleToViewer( pos, upright ): the angle for Start3D2D that turns a
// drawing at pos to this player
static int cam_AngleToViewer( lua_State *L )
{
	Vector pos = luaL_checkvector( L, 1 );
	QAngle angle = PlaneAngle( FaceViewer( pos, lua_toboolean( L, 2 ) != 0 ) );
	lua_pushangle( L, angle );
	return 1;
}

// cam.TextAngle( face ): the angle for Start3D2D of an upright drawing whose
// front faces the way of face
static int cam_TextAngle( lua_State *L )
{
	QAngle angle = PlaneAngle( luaL_checkangle( L, 1 ) );
	lua_pushangle( L, angle );
	return 1;
}

static int cam_EyePos( lua_State *L )
{
	Vector pos = MainViewOrigin();
	lua_pushvector( L, pos );
	return 1;
}

static const luaL_Reg camlib[] = {
	{ "Start3D2D", cam_Start3D2D },
	{ "End3D2D", cam_End3D2D },
	{ "AngleToViewer", cam_AngleToViewer },
	{ "TextAngle", cam_TextAngle },
	{ "EyePos", cam_EyePos },
	{ NULL, NULL }
};

LUALIB_API int luaopen_cam( lua_State *L )
{
	luaL_register( L, "cam", camlib );
	return 1;
}

//-----------------------------------------------------------------------------
// sb_text3d
//-----------------------------------------------------------------------------
class C_SBText3D;
static CUtlVector< C_SBText3D * > s_Texts;

class C_SBText3D : public C_BaseEntity
{
public:
	DECLARE_CLASS( C_SBText3D, C_BaseEntity );
	DECLARE_CLIENTCLASS();

	C_SBText3D() { s_Texts.AddToTail( this ); m_szText[0] = 0; }
	virtual ~C_SBText3D() { s_Texts.FindAndRemove( this ); }
	virtual bool ShouldDraw() { return false; }

	void DrawText3D();

	char m_szText[SB_TEXT3D_LENGTH];
	int m_iColor;
	float m_flSize;
	int m_iFont;
	int m_iFacing;
	QAngle m_angFace;
	bool m_bRelative;
	bool m_bDoubleSided;
	float m_flMaxDistance;
};

IMPLEMENT_CLIENTCLASS_DT( C_SBText3D, DT_SBText3D, CSBText3D )
	RecvPropString( RECVINFO( m_szText ) ),
	RecvPropInt( RECVINFO( m_iColor ) ),
	RecvPropFloat( RECVINFO( m_flSize ) ),
	RecvPropInt( RECVINFO( m_iFont ) ),
	RecvPropInt( RECVINFO( m_iFacing ) ),
	RecvPropQAngles( RECVINFO( m_angFace ) ),
	RecvPropBool( RECVINFO( m_bRelative ) ),
	RecvPropBool( RECVINFO( m_bDoubleSided ) ),
	RecvPropFloat( RECVINFO( m_flMaxDistance ) ),
END_RECV_TABLE()

#define SB_TEXT3D_PIXELS	64		// the fonts are drawn this tall and scaled

static vgui::HFont TextFont( int i )
{
	static vgui::HFont fonts[SB_TEXT3D_FONTS];
	static const char *const faces[SB_TEXT3D_FONTS] = { "Verdana", "Verdana", "Courier New", "Impact" };
	static const int weights[SB_TEXT3D_FONTS] = { 500, 800, 600, 500 };
	i = clamp( i, 0, SB_TEXT3D_FONTS - 1 );
	if ( !fonts[i] )
	{
		fonts[i] = vgui::surface()->CreateFont();
		vgui::surface()->SetFontGlyphSet( fonts[i], faces[i], SB_TEXT3D_PIXELS, weights[i], 0, 0, vgui::ISurface::FONTFLAG_ANTIALIAS );
	}
	return fonts[i];
}

void C_SBText3D::DrawText3D()
{
	Vector pos = GetAbsOrigin();
	Vector toViewer = MainViewOrigin() - pos;
	if ( !m_szText[0] || toViewer.Length() > m_flMaxDistance )
		return;

	QAngle face;
	if ( m_iFacing != SB_TEXT3D_FIXED )
		face = FaceViewer( pos, m_iFacing == SB_TEXT3D_UPRIGHT );
	else if ( m_bRelative && GetMoveParent() )
	{
		matrix3x4_t local, world;
		AngleMatrix( m_angFace, local );
		ConcatTransforms( GetMoveParent()->EntityToWorldTransform(), local, world );
		MatrixAngles( world, face );
	}
	else
		face = m_angFace;

	Vector normal, right, up;
	AngleVectors( face, &normal, &right, &up );
	if ( DotProduct( normal, toViewer ) < 0 )
	{
		if ( !m_bDoubleSided )
			return;
		// turned around, so it reads from behind too
		normal = -normal;
	}
	Vector x = CrossProduct( up, normal );

	vgui::HFont font = TextFont( m_iFont );
	wchar_t wide[SB_TEXT3D_LENGTH];
	Q_UTF8ToUnicode( m_szText, wide, sizeof( wide ) );
	wide[SB_TEXT3D_LENGTH - 1] = 0;

	int tall = vgui::surface()->GetFontTall( font );
	if ( tall <= 0 )
		return;
	int lines = 1;
	for ( const wchar_t *p = wide; *p; p++ )
		lines += *p == L'\n';
	lines = MIN( lines, 32 );

	// the size is the height of a line; the block stands on the position
	float scale = m_flSize / tall;
	Begin3D2D( pos, x * scale, -up * scale, normal );
	vgui::surface()->DrawSetTextFont( font );
	vgui::surface()->DrawSetTextColor( m_iColor & 0xff, ( m_iColor >> 8 ) & 0xff, ( m_iColor >> 16 ) & 0xff, ( m_iColor >> 24 ) & 0xff );
	wchar_t *start = wide;
	for ( int line = 0; line < lines; line++ )
	{
		wchar_t *end = start;
		while ( *end && *end != L'\n' )
			end++;
		bool more = *end != 0;
		*end = 0;
		int w = 0, h = 0;
		vgui::surface()->GetTextSize( font, start, w, h );
		vgui::surface()->DrawSetTextPos( -w / 2, -tall * ( lines - line ) );
		vgui::surface()->DrawPrintText( start, end - start );
		if ( !more )
			break;
		start = end + 1;
	}
	End3D2D();
}

//-----------------------------------------------------------------------------
// called by the view after the translucent things of the main view
//-----------------------------------------------------------------------------
void SB_DrawWorld3D2D()
{
	if ( s_bInPass || CurrentViewID() != VIEW_MAIN )
		return;
	s_bInPass = true;
	FOR_EACH_VEC( s_Texts, i )
	{
		if ( !s_Texts[i]->IsDormant() )
			s_Texts[i]->DrawText3D();
	}
	BEGIN_LUA_CALL_HOOK( "PostDrawTranslucentRenderables" );
		lua_pushboolean( L, 0 );
		lua_pushboolean( L, 0 );
	END_LUA_CALL_HOOK( 2, 0 );
	// a hook that failed or forgot leaves nothing behind
	End3D2D();
	s_bInPass = false;
}
