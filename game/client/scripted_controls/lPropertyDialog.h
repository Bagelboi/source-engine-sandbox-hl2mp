//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: a PropertyDialog made by a script
//
//===========================================================================//

#ifndef LPROPERTYDIALOG_H
#define LPROPERTYDIALOG_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/PropertyDialog.h>
#include <vgui_controls/lPanel.h>

namespace vgui
{

class LPropertyDialog : public PropertyDialog, public CLuaPanel
{
	DECLARE_CLASS_SIMPLE( LPropertyDialog, PropertyDialog );

public:
	LPropertyDialog(Panel *parent, const char *panelName, lua_State *L);

protected:
	// Called when the OK button is pressed.  Simply closes the dialog.
	virtual bool OnOK(bool applyOnly);

	// called when the Cancel button is pressed
	virtual void OnCancel();

	// vgui overrides
	virtual void PerformLayout();
	virtual void OnCommand(const char *command);
	virtual void OnKeyCodeTyped(KeyCode code);

public:
	void EnableApplyButton(bool bEnable);
};

} // namespace vgui

#endif // LPROPERTYDIALOG_H
