//===========================================================================//
//
// Purpose: a TextEntry and a RichText made by a script
//
//===========================================================================//

#ifndef LTEXTENTRY_H
#define LTEXTENTRY_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/TextEntry.h>
#include <vgui_controls/RichText.h>
#include <vgui_controls/lPanel.h>

namespace vgui
{

class LTextEntry : public TextEntry, public CLuaPanel
{
	DECLARE_CLASS_SIMPLE( LTextEntry, TextEntry );

public:
	LTextEntry( Panel *parent, const char *panelName, lua_State *L );

	// inserts at the caret, over the selection
	void InsertWide( const wchar_t *text, int length );
	// the whole text, zero terminated
	void CopyText( CUtlVector< wchar_t > &text );
	bool Selection( int &from, int &to );

	void SetScriptFont( HFont font );
	void SetScriptColors( const Color *pText, const Color *pBack );
	void SetScriptSelectionColors( const Color &text, const Color &back );
	// draws the engine's scroll bar like the Derma one
	void SkinScrollBar();

	int m_nTabSpaces;	// 0: Tab is not text
	bool m_bCatchEnter;

	virtual void ApplySchemeSettings( IScheme *pScheme );
	virtual void OnKeyCodeTyped( KeyCode code );
	virtual void OnKeyTyped( wchar_t unichar );
	virtual void OnSetFocus();
	virtual void OnKillFocus();
	virtual void OnThink();
	virtual void Paint();
	virtual void PerformLayout();
	virtual void FireActionSignal();

private:
	void CallSimple( const char *pName );
	void ApplyColors();

	bool m_bHasTextColor, m_bHasBackColor;
	Color m_TextColor, m_BackColor;
	Color m_SelectionTextColor, m_SelectionBackColor;
};

class LRichText : public RichText, public CLuaPanel
{
	DECLARE_CLASS_SIMPLE( LRichText, RichText );

public:
	LRichText( Panel *parent, const char *panelName, lua_State *L );

	void SetScriptFont( HFont font );
	void SetScriptColors( const Color *pText, const Color *pBack );
	virtual void ApplySchemeSettings( IScheme *pScheme );

private:
	HFont m_hFont;
	bool m_bHasTextColor, m_bHasBackColor;
	Color m_TextColor, m_BackColor;
};

} // namespace vgui

#endif // LTEXTENTRY_H
