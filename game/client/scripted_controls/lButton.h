//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: a Button made by a script
//
//===========================================================================//

#ifndef LBUTTON_H
#define LBUTTON_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/Button.h>
#include <vgui_controls/lPanel.h>

namespace vgui
{

class LButton : public Button, public CLuaPanel
{
	DECLARE_CLASS_SIMPLE( LButton, Button );

public:
	LButton(Panel *parent, const char *panelName, const char *text, Panel *pActionSignalTarget, const char *pCmd, lua_State *L);
};

} // namespace vgui

#endif // LBUTTON_H
