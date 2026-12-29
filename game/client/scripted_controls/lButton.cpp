//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: a panel class scripts can create and its Lua bindings
//
//===========================================================================//

#include "cbase.h"
#include "vgui_int.h"
#include "luamanager.h"
#include "luasrclib.h"
#include <vgui_controls/lPanel.h>
#include "lColor.h"
#include "scripted_controls/lButton.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

LButton::LButton(Panel *parent, const char *panelName, const char *text, Panel *pActionSignalTarget, const char *pCmd, lua_State *L)
	: Button(parent, panelName, text, pActionSignalTarget, pCmd), CLuaPanel(L, this)
{
}


LUAPANEL_GET(Button, IsArmed, 1, lua_pushboolean(L, p->IsArmed()))
LUAPANEL_GET(Button, IsBlinking, 1, lua_pushboolean(L, p->IsBlinking()))
LUAPANEL_GET(Button, IsDepressed, 1, lua_pushboolean(L, p->IsDepressed()))
LUAPANEL_GET(Button, IsDrawingFocusBox, 1, lua_pushboolean(L, p->IsDrawingFocusBox()))
LUAPANEL_GET(Button, IsSelected, 1, lua_pushboolean(L, p->IsSelected()))
LUAPANEL_GET(Button, IsUseCaptureMouseEnabled, 1, lua_pushboolean(L, p->IsUseCaptureMouseEnabled()))
LUAPANEL_GET(Button, ShouldPaint, 1, lua_pushboolean(L, p->ShouldPaint()))
LUAPANEL_GET(Button, GetButtonBgColor, 1, lua_pushcolor(L, p->GetButtonBgColor()))
LUAPANEL_GET(Button, GetButtonFgColor, 1, lua_pushcolor(L, p->GetButtonFgColor()))
LUAPANEL_SET(Button, DoClick, p->DoClick())
LUAPANEL_SET(Button, FireActionSignal, p->FireActionSignal())
LUAPANEL_SET(Button, SizeToContents, p->SizeToContents())
LUAPANEL_SET(Button, ForceDepressed, p->ForceDepressed(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Button, SetArmed, p->SetArmed(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Button, SetBlink, p->SetBlink(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Button, SetButtonBorderEnabled, p->SetButtonBorderEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Button, SetSelected, p->SetSelected(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Button, SetShouldPaint, p->SetShouldPaint(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Button, SetUseCaptureMouse, p->SetUseCaptureMouse(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Button, SetArmedColor, p->SetArmedColor(luaL_checkcolor(L, 2), luaL_checkcolor(L, 3)))
LUAPANEL_SET(Button, SetDefaultColor, p->SetDefaultColor(luaL_checkcolor(L, 2), luaL_checkcolor(L, 3)))
LUAPANEL_SET(Button, SetDepressedColor, p->SetDepressedColor(luaL_checkcolor(L, 2), luaL_checkcolor(L, 3)))
LUAPANEL_SET(Button, SetBlinkColor, p->SetBlinkColor(luaL_checkcolor(L, 2)))
LUAPANEL_SET(Button, SetArmedSound, p->SetArmedSound(luaL_checkstring(L, 2)))
LUAPANEL_SET(Button, SetDepressedSound, p->SetDepressedSound(luaL_checkstring(L, 2)))
LUAPANEL_SET(Button, SetReleasedSound, p->SetReleasedSound(luaL_checkstring(L, 2)))
LUAPANEL_SET(Button, SetText, p->SetText(luaL_checkstring(L, 2)))
LUAPANEL_SET(Button, SetCommand, p->SetCommand(luaL_checkstring(L, 2)))

#define M(name) {#name, Button_##name}
static const luaL_Reg Buttonmeta[] = {
  M(DoClick), M(FireActionSignal), M(ForceDepressed), M(GetButtonBgColor), M(GetButtonFgColor), M(IsArmed), M(IsBlinking), M(IsDepressed), M(IsDrawingFocusBox), M(IsSelected), M(IsUseCaptureMouseEnabled), M(SetArmed), M(SetArmedColor), M(SetArmedSound), M(SetBlink), M(SetBlinkColor), M(SetButtonBorderEnabled), M(SetCommand), M(SetDefaultColor), M(SetDepressedColor), M(SetDepressedSound), M(SetReleasedSound), M(SetSelected), M(SetShouldPaint), M(SetText), M(SetUseCaptureMouse), M(ShouldPaint), M(SizeToContents),
  {NULL, NULL}
};
#undef M

static int luasrc_Button (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_checkstring(L, 2);
  const char *pText = luaL_checkstring(L, 3);
  Panel *pTarget = lua_isnoneornil(L, 4) ? NULL : luaL_checkparentpanel(L, 4);
  const char *pCommand = luaL_optstring(L, 5, NULL);
  lua_pushpanel(L, new LButton(pParent, pName, pText, pTarget, pCommand, pState));
  return 1;
}

static const luaL_Reg Button_funcs[] = {
  {"Button", luasrc_Button},
  {NULL, NULL}
};

/*
** Open Button object
*/
LUALIB_API int luaopen_vgui_Button (lua_State *L) {
  luasrc_newpanelclass(L, "Button", Buttonmeta, "Panel");
  lua_pop(L, 1);
  luaL_register(L, "vgui", Button_funcs);
  lua_pop(L, 1);
  return 0;
}
