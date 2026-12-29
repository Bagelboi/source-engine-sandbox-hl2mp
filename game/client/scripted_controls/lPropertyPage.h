//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: a PropertyPage made by a script
//
//===========================================================================//

#ifndef LPROPERTYPAGE_H
#define LPROPERTYPAGE_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/PropertyPage.h>
#include <vgui_controls/lPanel.h>

namespace vgui
{

class LPropertyPage : public PropertyPage, public CLuaPanel
{
	DECLARE_CLASS_SIMPLE( LPropertyPage, PropertyPage );

public:
	LPropertyPage(Panel *parent, const char *panelName, lua_State *L);

	// Called when page is loaded.  Data should be reloaded from document into controls.
	MESSAGE_FUNC( OnResetData, "ResetData" );

	// Called when the OK / Apply button is pressed.  Changed data should be written into document.
	MESSAGE_FUNC( OnApplyChanges, "ApplyChanges" );

	// called when the page is shown/hidden
	MESSAGE_FUNC( OnPageShow, "PageShow" );
	MESSAGE_FUNC( OnPageHide, "PageHide" );

	virtual void OnKeyCodeTyped(KeyCode code);
	virtual bool HasUserConfigSettings() { return true; }

protected:
	// called to be notified of the tab button used to Activate this page
	// if overridden this must be chained back to
	MESSAGE_FUNC_PTR( OnPageTabActivated, "PageTabActivated", panel );

private:
	PHandle _pageTab;

};

} // namespace vgui

#endif // LPROPERTYPAGE_H
