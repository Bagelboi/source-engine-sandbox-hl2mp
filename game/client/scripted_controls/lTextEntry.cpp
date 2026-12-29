//===========================================================================//
//
// Purpose: vgui.TextEntry and vgui.RichText. Every method needs a panel made by
//          a script: the game's own text fields hold what the player typed
//          there, which scripts may not read. Nothing here reaches the
//          clipboard; copy and paste are only the player's own keys and menu.
//
//===========================================================================//

#include "cbase.h"
#include <vgui/IScheme.h>
#include <vgui/IInput.h>
#include <vgui/ISurface.h>
#include <vgui/ILocalize.h>
#include <vgui_controls/Controls.h>
#include "vgui_int.h"
#include "luamanager.h"
#include "luasrclib.h"
#include <vgui_controls/lPanel.h>
#include <vgui/lvgui.h>
#include "lColor.h"
#include "scripted_controls/lTextEntry.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

// characters a field or a log holds, so a script cannot stall the game with text
#define LUA_MAX_TEXT_CHARS	65536

LTextEntry::LTextEntry( Panel *parent, const char *panelName, lua_State *L ) : TextEntry( parent, panelName ), CLuaPanel( L, this )
{
	m_nTabSpaces = 0;
	m_bCatchEnter = false;
	m_bHasTextColor = m_bHasBackColor = false;
	SetAllowNonAsciiCharacters( true );
	SetLanguageShown( false );
	SetMaximumCharCount( LUA_MAX_TEXT_CHARS );
	// the scheme is applied now, so it does not undo what a script sets
	MakeReadyForUse();
}

void LTextEntry::CopyText( CUtlVector< wchar_t > &text )
{
	text.SetCount( GetTextLength() + 1 );
	GetText( text.Base(), text.Count() * sizeof( wchar_t ) );
}

bool LTextEntry::Selection( int &from, int &to )
{
	if ( !GetSelectedRange( from, to ) )
		return false;
	from = clamp( from, 0, GetTextLength() );
	to = clamp( to, 0, GetTextLength() );
	return to > from;
}

// the text is set as a whole: inserting character by character is quadratic
void LTextEntry::InsertWide( const wchar_t *text, int length )
{
	CUtlVector< wchar_t > old, result;
	CopyText( old );
	int from = GetCaretPos(), to = from;
	Selection( from, to );
	from = clamp( from, 0, old.Count() - 1 );
	to = clamp( to, from, old.Count() - 1 );

	int room = GetMaximumCharCount() < 0 ? LUA_MAX_TEXT_CHARS : GetMaximumCharCount();
	room -= old.Count() - 1 - ( to - from );
	length = clamp( length, 0, MAX( room, 0 ) );

	result.AddMultipleToTail( from, old.Base() );
	for ( int i = 0; i < length; i++ )
	{
		if ( text[i] != L'\r' && ( text[i] != L'\n' || IsMultiline() ) )
			result.AddToTail( text[i] );
	}
	int caret = result.Count();
	result.AddMultipleToTail( old.Count() - to, old.Base() + to );

	SaveUndoState();
	SetText( result.Base() );
	SetCaretPos( caret );
	FireActionSignal();
}

void LTextEntry::ApplyColors()
{
	if ( m_bHasTextColor )
		SetFgColor( m_TextColor );
	if ( m_bHasBackColor )
		SetBgColor( m_BackColor );
}

void LTextEntry::SetScriptFont( HFont font )
{
	SetFont( font );
	InvalidateLineBreaks();
}

void LTextEntry::SetScriptColors( const Color *pText, const Color *pBack )
{
	if ( pText )
	{
		m_bHasTextColor = true;
		m_TextColor = *pText;
	}
	if ( pBack )
	{
		m_bHasBackColor = true;
		m_BackColor = *pBack;
	}
	ApplyColors();
	Repaint();
}

void LTextEntry::ApplySchemeSettings( IScheme *pScheme )
{
	BaseClass::ApplySchemeSettings( pScheme );
	ApplyColors();
}

void LTextEntry::CallSimple( const char *pName )
{
	BEGIN_LUA_CALL_PANEL_METHOD( pName );
	END_LUA_CALL_PANEL_METHOD( 0, 0 );
}

void LTextEntry::OnKeyCodeTyped( KeyCode code )
{
	bool bStop = false;
	BEGIN_LUA_CALL_PANEL_METHOD( "OnKeyCodeTyped" );
		lua_pushinteger( m_lua_State, code );
	END_LUA_CALL_PANEL_METHOD( 1, 1 );
	if ( luasrc_canhookpanel( m_lua_State ) )
	{
		bStop = lua_isboolean( m_lua_State, -1 ) && lua_toboolean( m_lua_State, -1 );
		lua_pop( m_lua_State, 1 );
	}
	if ( bStop )
		return;

	bool ctrl = vgui::input()->IsKeyDown( KEY_LCONTROL ) || vgui::input()->IsKeyDown( KEY_RCONTROL );
	if ( code == KEY_PAD_ENTER )
		code = KEY_ENTER;

	if ( code == KEY_TAB && m_nTabSpaces > 0 && IsEditable() && !ctrl )
	{
		InsertWide( L"                ", m_nTabSpaces );
		return;
	}

	// before the base, which may send the key on to a parent
	bool bEnter = code == KEY_ENTER && !ctrl && !( IsMultiline() && m_bCatchEnter );
	BaseClass::OnKeyCodeTyped( code );
	if ( bEnter )
		CallSimple( "OnEnter" );
	// undo changes the text without saying so
	if ( code == KEY_Z && ctrl && IsEditable() )
		FireActionSignal();
}

void LTextEntry::OnKeyTyped( wchar_t unichar )
{
	bool bStop = false;
	if ( !iswcntrl( unichar ) )
	{
		char utf8[8];
		wchar_t wide[2] = { unichar, 0 };
		V_UnicodeToUTF8( wide, utf8, sizeof( utf8 ) );
		BEGIN_LUA_CALL_PANEL_METHOD( "AllowInput" );
			lua_pushstring( m_lua_State, utf8 );
		END_LUA_CALL_PANEL_METHOD( 1, 1 );
		if ( luasrc_canhookpanel( m_lua_State ) )
		{
			bStop = lua_isboolean( m_lua_State, -1 ) && lua_toboolean( m_lua_State, -1 );
			lua_pop( m_lua_State, 1 );
		}
	}
	if ( !bStop )
		BaseClass::OnKeyTyped( unichar );
}

void LTextEntry::OnSetFocus()
{
	BaseClass::OnSetFocus();
	CallSimple( "OnGetFocus" );
}

void LTextEntry::OnKillFocus()
{
	BaseClass::OnKillFocus();
	CallSimple( "OnLoseFocus" );
}

void LTextEntry::OnThink()
{
	BaseClass::OnThink();
	CallSimple( "OnThink" );
}

// over the text, which TextEntry draws as its background
void LTextEntry::Paint()
{
	BaseClass::Paint();
	int wide, tall;
	GetSize( wide, tall );
	BEGIN_LUA_CALL_PANEL_METHOD( "Paint" );
		lua_pushinteger( m_lua_State, wide );
		lua_pushinteger( m_lua_State, tall );
	END_LUA_CALL_PANEL_METHOD( 2, 0 );
}

void LTextEntry::PerformLayout()
{
	BaseClass::PerformLayout();
	CallSimple( "PerformLayout" );
}

void LTextEntry::FireActionSignal()
{
	BaseClass::FireActionSignal();
	CallSimple( "OnChange" );
}


LRichText::LRichText( Panel *parent, const char *panelName, lua_State *L ) : RichText( parent, panelName ), CLuaPanel( L, this )
{
	m_hFont = INVALID_FONT;
	m_bHasTextColor = m_bHasBackColor = false;
	SetMaximumCharCount( LUA_MAX_TEXT_CHARS );
	MakeReadyForUse();
}

void LRichText::SetScriptFont( HFont font )
{
	m_hFont = font;
	SetFont( font );
}

void LRichText::SetScriptColors( const Color *pText, const Color *pBack )
{
	if ( pText )
	{
		m_bHasTextColor = true;
		m_TextColor = *pText;
		SetFgColor( m_TextColor );
	}
	if ( pBack )
	{
		m_bHasBackColor = true;
		m_BackColor = *pBack;
		SetBgColor( m_BackColor );
	}
	Repaint();
}

void LRichText::ApplySchemeSettings( IScheme *pScheme )
{
	BaseClass::ApplySchemeSettings( pScheme );
	if ( m_hFont != INVALID_FONT )
		SetFont( m_hFont );
	if ( m_bHasTextColor )
		SetFgColor( m_TextColor );
	if ( m_bHasBackColor )
		SetBgColor( m_BackColor );
}


// UTF-8 to wide, at most LUA_MAX_TEXT_CHARS characters
static void CheckWide( lua_State *L, int narg, CUtlVector< wchar_t > &wide )
{
	size_t length;
	const char *text = luaL_checklstring( L, narg, &length );
	int count = (int)MIN( length, (size_t)LUA_MAX_TEXT_CHARS ) + 1;
	wide.SetCount( count );
	V_UTF8ToUnicode( text, wide.Base(), count * sizeof( wchar_t ) );
	wide[count - 1] = 0;
}

static void PushWide( lua_State *L, const wchar_t *text, int length )
{
	CUtlVector< wchar_t > part;
	part.AddMultipleToTail( length, text );
	part.AddToTail( 0 );
	CUtlVector< char > utf8;
	utf8.SetCount( length * 4 + 1 );
	V_UnicodeToUTF8( part.Base(), utf8.Base(), utf8.Count() );
	lua_pushstring( L, utf8.Base() );
}

// a font, or the table surface.CreateFont of the game's scripts returns
static HFont CheckFont( lua_State *L, int narg )
{
	if ( lua_istable( L, narg ) )
	{
		lua_getfield( L, narg, "font" );
		HFont font = luaL_checkfont( L, -1 );
		lua_pop( L, 1 );
		return font;
	}
	return luaL_checkfont( L, narg );
}

LUAPANEL_GET(LTextEntry, GetText, 1, CUtlVector< wchar_t > text; p->CopyText(text); PushWide(L, text.Base(), text.Count() - 1))
LUAPANEL_GET(LTextEntry, GetTextLength, 1, lua_pushinteger(L, p->GetTextLength()))
LUAPANEL_GET(LTextEntry, GetCaretPos, 1, lua_pushinteger(L, p->GetCaretPos()))
LUAPANEL_GET(LTextEntry, GetNumLines, 1, lua_pushinteger(L, p->IsMultiline() ? p->GetNumLines() : 1))
LUAPANEL_GET(LTextEntry, IsEditable, 1, lua_pushboolean(L, p->IsEditable()))
LUAPANEL_GET(LTextEntry, IsMultiline, 1, lua_pushboolean(L, p->IsMultiline()))
LUAPANEL_GET(LTextEntry, GetMaximumCharCount, 1, lua_pushinteger(L, p->GetMaximumCharCount()))

LUAPANEL_SET(LTextEntry, SetText, CUtlVector< wchar_t > text; CheckWide(L, 2, text);
	int limit = p->GetMaximumCharCount();
	if (limit >= 0 && limit < text.Count() - 1) text[limit] = 0;
	p->SetText(text.Base()); p->SetCaretPos(0))
LUAPANEL_SET(LTextEntry, InsertText, CUtlVector< wchar_t > text; CheckWide(L, 2, text); p->InsertWide(text.Base(), wcslen(text.Base())))
LUAPANEL_SET(LTextEntry, SetCaretPos, p->SetCaretPos(luaL_checkint(L, 2)))
LUAPANEL_SET(LTextEntry, SetSelection, p->SetSelectionRange(luaL_checkint(L, 2), luaL_checkint(L, 3)))
LUAPANEL_SET(LTextEntry, SelectAllText, p->SetSelectionRange(0, p->GetTextLength()))
LUAPANEL_SET(LTextEntry, SelectNone, p->SelectNone())
LUAPANEL_SET(LTextEntry, Undo, p->Undo(); p->InvalidateLineBreaks(); p->FireActionSignal())
LUAPANEL_SET(LTextEntry, SetEditable, p->SetEditable(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(LTextEntry, SetMultiline, p->SetMultiline(luaL_checkboolean(L, 2) != 0); p->InvalidateLineBreaks())
LUAPANEL_SET(LTextEntry, SetCatchEnterKey, p->m_bCatchEnter = luaL_checkboolean(L, 2) != 0; p->SetCatchEnterKey(p->m_bCatchEnter))
LUAPANEL_SET(LTextEntry, SetTabInsert, p->m_nTabSpaces = clamp(luaL_checkint(L, 2), 0, 16))
LUAPANEL_SET(LTextEntry, SetLineWrap, p->SetLineWrap(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(LTextEntry, SetVerticalScrollbar, p->SetVerticalScrollbar(luaL_checkboolean(L, 2) != 0); p->InvalidateLineBreaks())
LUAPANEL_SET(LTextEntry, SetFont, p->SetScriptFont(CheckFont(L, 2)))
LUAPANEL_SET(LTextEntry, SetTextColor, Color c = luaL_checkcolor(L, 2); p->SetScriptColors(&c, NULL))
LUAPANEL_SET(LTextEntry, SetBackgroundColor, Color c = luaL_checkcolor(L, 2); p->SetScriptColors(NULL, &c))
LUAPANEL_SET(LTextEntry, SetSelectionColors, p->SetSelectionTextColor(luaL_checkcolor(L, 2)); p->SetSelectionBgColor(luaL_checkcolor(L, 3)))
LUAPANEL_SET(LTextEntry, SetMaximumCharCount, int n = luaL_checkint(L, 2);
	p->SetMaximumCharCount(n < 0 || n > LUA_MAX_TEXT_CHARS ? LUA_MAX_TEXT_CHARS : n))
LUAPANEL_SET(LTextEntry, SetNumeric, p->SetAllowNumericInputOnly(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(LTextEntry, SetTextHidden, p->SetTextHidden(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(LTextEntry, GotoTextStart, p->SetCaretPos(0))
LUAPANEL_SET(LTextEntry, GotoTextEnd, p->SetCaretPos(p->GetTextLength()))

// nil without a selection, else the positions before and after it
static int LTextEntry_GetSelection (lua_State *L) {
  LTextEntry *p = luaL_checkscriptclass< LTextEntry >(L, 1, "TextEntry");
  int from, to;
  if (!p->Selection(from, to))
    return 0;
  lua_pushinteger(L, from);
  lua_pushinteger(L, to);
  return 2;
}

static int LTextEntry_GetSelectedText (lua_State *L) {
  LTextEntry *p = luaL_checkscriptclass< LTextEntry >(L, 1, "TextEntry");
  int from = 0, to = 0;
  CUtlVector< wchar_t > text;
  p->CopyText(text);
  if (!p->Selection(from, to))
    from = to = 0;
  PushWide(L, text.Base() + from, to - from);
  return 1;
}

// the line of the text (not of the wrapped display) and the column, from 1
static int LTextEntry_GetCaretLineColumn (lua_State *L) {
  LTextEntry *p = luaL_checkscriptclass< LTextEntry >(L, 1, "TextEntry");
  CUtlVector< wchar_t > text;
  p->CopyText(text);
  int caret = clamp(p->GetCaretPos(), 0, text.Count() - 1);
  int line = 1, column = 1;
  for (int i = 0; i < caret; i++) {
    if (text[i] == L'\n') {
      line++;
      column = 1;
    }
    else
      column++;
  }
  lua_pushinteger(L, line);
  lua_pushinteger(L, column);
  return 2;
}

#define M(name) {#name, LTextEntry_##name}
static const luaL_Reg TextEntrymeta[] = {
  M(GetCaretLineColumn), M(GetCaretPos), M(GetMaximumCharCount), M(GetNumLines), M(GetSelectedText),
  M(GetSelection), M(GetText), M(GetTextLength), M(GotoTextEnd), M(GotoTextStart), M(InsertText),
  M(IsEditable), M(IsMultiline), M(SelectAllText), M(SelectNone), M(SetBackgroundColor), M(SetCaretPos),
  M(SetCatchEnterKey), M(SetEditable), M(SetFont), M(SetLineWrap), M(SetMaximumCharCount),
  M(SetMultiline), M(SetNumeric), M(SetSelection), M(SetSelectionColors), M(SetTabInsert), M(SetText),
  M(SetTextColor), M(SetTextHidden), M(SetVerticalScrollbar), M(Undo),
  {NULL, NULL}
};
#undef M

LUAPANEL_SET(LRichText, SetText, CUtlVector< wchar_t > text; CheckWide(L, 2, text); p->SetText(text.Base()))
LUAPANEL_SET(LRichText, AppendText, CUtlVector< wchar_t > text; CheckWide(L, 2, text); p->InsertString(text.Base()))
LUAPANEL_SET(LRichText, InsertColorChange, p->InsertColorChange(luaL_checkcolor(L, 2)))
LUAPANEL_SET(LRichText, GotoTextStart, p->GotoTextStart())
LUAPANEL_SET(LRichText, GotoTextEnd, p->GotoTextEnd())
LUAPANEL_SET(LRichText, SetFont, p->SetScriptFont(CheckFont(L, 2)))
LUAPANEL_SET(LRichText, SetVerticalScrollbar, p->SetVerticalScrollbar(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(LRichText, SetTextColor, Color c = luaL_checkcolor(L, 2); p->SetScriptColors(&c, NULL))
LUAPANEL_SET(LRichText, SetBackgroundColor, Color c = luaL_checkcolor(L, 2); p->SetScriptColors(NULL, &c))

static int LRichText_GetText (lua_State *L) {
  LRichText *p = luaL_checkscriptclass< LRichText >(L, 1, "RichText");
  CUtlVector< wchar_t > text;
  text.SetCount(LUA_MAX_TEXT_CHARS + 1);
  text[0] = 0;
  p->GetText(0, text.Base(), text.Count() * sizeof( wchar_t ));
  text[LUA_MAX_TEXT_CHARS] = 0;
  PushWide(L, text.Base(), wcslen(text.Base()));
  return 1;
}

#define M(name) {#name, LRichText_##name}
static const luaL_Reg RichTextmeta[] = {
  M(AppendText), M(GetText), M(GotoTextEnd), M(GotoTextStart), M(InsertColorChange), M(SetBackgroundColor),
  M(SetFont), M(SetText), M(SetTextColor), M(SetVerticalScrollbar),
  {NULL, NULL}
};
#undef M

static int luasrc_TextEntry (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_optstring(L, 2, NULL);
  lua_pushpanel(L, new LTextEntry(pParent, pName, pState));
  return 1;
}

static int luasrc_RichText (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_optstring(L, 2, NULL);
  lua_pushpanel(L, new LRichText(pParent, pName, pState));
  return 1;
}

static const luaL_Reg TextEntry_funcs[] = {
  {"TextEntry", luasrc_TextEntry},
  {"RichText", luasrc_RichText},
  {NULL, NULL}
};

/*
** Open TextEntry and RichText
*/
LUALIB_API int luaopen_vgui_TextEntry (lua_State *L) {
  luasrc_newpanelclass(L, "TextEntry", TextEntrymeta, "Panel");
  lua_pop(L, 1);
  luasrc_newpanelclass(L, "RichText", RichTextmeta, "Panel");
  lua_pop(L, 1);
  luaL_register(L, "vgui", TextEntry_funcs);
  lua_pop(L, 1);
  return 0;
}
