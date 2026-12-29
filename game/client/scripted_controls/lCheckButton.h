//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: a CheckButton made by a script
//
//===========================================================================//

#ifndef LCHECKBUTTON_H
#define LCHECKBUTTON_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/CheckButton.h>
#include <vgui_controls/lPanel.h>

namespace vgui
{

class LCheckButton : public CheckButton, public CLuaPanel
{
	DECLARE_CLASS_SIMPLE( LCheckButton, CheckButton );

public:
	LCheckButton(Panel *parent, const char *panelName, const char *text, lua_State *L);

protected:
	MESSAGE_FUNC( OnCheckButtonChecked, "CheckButtonChecked" );
};

} // namespace vgui

#endif // LCHECKBUTTON_H
