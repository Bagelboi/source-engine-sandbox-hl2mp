//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: calls the HudViewportPaint hook under the HUD
//
//===========================================================================//

#ifndef SCRIPTEDHUDVIEWPORT_H
#define SCRIPTEDHUDVIEWPORT_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/EditablePanel.h>

class CScriptedHudViewport : public vgui::EditablePanel
{
	DECLARE_CLASS_SIMPLE( CScriptedHudViewport, vgui::EditablePanel );

public:
	CScriptedHudViewport();

	virtual void SetParent( vgui::VPANEL parent );
	virtual void Paint();
};

#endif // SCRIPTEDHUDVIEWPORT_H
