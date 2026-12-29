//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: the panel scripts put their own panels in
//
//===========================================================================//

#ifndef SCRIPTEDCLIENTLUAPANEL_H
#define SCRIPTEDCLIENTLUAPANEL_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/EditablePanel.h>

class CScriptedClientLuaPanel : public vgui::EditablePanel
{
	DECLARE_CLASS_SIMPLE( CScriptedClientLuaPanel, vgui::EditablePanel );

public:
	CScriptedClientLuaPanel();

	virtual void SetParent( vgui::VPANEL parent );
	virtual void Paint();
};

#endif // SCRIPTEDCLIENTLUAPANEL_H
