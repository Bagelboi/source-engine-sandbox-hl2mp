//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: a Frame made by a script
//
//===========================================================================//

#ifndef LFRAME_H
#define LFRAME_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/Frame.h>
#include <vgui_controls/lPanel.h>

namespace vgui
{

class LFrame : public Frame, public CLuaPanel
{
	DECLARE_CLASS_SIMPLE( LFrame, Frame );

public:
	LFrame(Panel *parent, const char *panelName, bool showTaskbarIcon, lua_State *L);
};

} // namespace vgui

#endif // LFRAME_H
