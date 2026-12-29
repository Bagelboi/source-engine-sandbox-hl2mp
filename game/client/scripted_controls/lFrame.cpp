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
#include "scripted_controls/lFrame.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

LFrame::LFrame(Panel *parent, const char *panelName, bool showTaskbarIcon, lua_State *L) : Frame(parent, panelName, showTaskbarIcon), CLuaPanel(L, this)
{
}


LUAPANEL_GET(Frame, GetBottomRightSize, 1, lua_pushinteger(L, p->GetBottomRightSize()))
LUAPANEL_GET(Frame, GetCaptionHeight, 1, lua_pushinteger(L, p->GetCaptionHeight()))
LUAPANEL_GET(Frame, GetCornerSize, 1, lua_pushinteger(L, p->GetCornerSize()))
LUAPANEL_GET(Frame, GetDraggerSize, 1, lua_pushinteger(L, p->GetDraggerSize()))
LUAPANEL_GET(Frame, CanChainKeysToParent, 1, lua_pushboolean(L, p->CanChainKeysToParent()))
LUAPANEL_GET(Frame, GetClipToParent, 1, lua_pushboolean(L, p->GetClipToParent()))
LUAPANEL_GET(Frame, IsMinimized, 1, lua_pushboolean(L, p->IsMinimized()))
LUAPANEL_GET(Frame, IsMoveable, 1, lua_pushboolean(L, p->IsMoveable()))
LUAPANEL_GET(Frame, IsSizeable, 1, lua_pushboolean(L, p->IsSizeable()))
LUAPANEL_GET(Frame, IsSmallCaption, 1, lua_pushboolean(L, p->IsSmallCaption()))
LUAPANEL_SET(Frame, Activate, p->Activate())
LUAPANEL_SET(Frame, Close, p->Close())
LUAPANEL_SET(Frame, CloseModal, p->CloseModal())
LUAPANEL_SET(Frame, DisableFadeEffect, p->DisableFadeEffect())
LUAPANEL_SET(Frame, MoveToCenterOfScreen, p->MoveToCenterOfScreen())
LUAPANEL_SET(Frame, PlaceUnderCursor, p->PlaceUnderCursor())
LUAPANEL_SET(Frame, SetChainKeysToParent, p->SetChainKeysToParent(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetClipToParent, p->SetClipToParent(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetCloseButtonVisible, p->SetCloseButtonVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetDeleteSelfOnClose, p->SetDeleteSelfOnClose(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetMaximizeButtonVisible, p->SetMaximizeButtonVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetMenuButtonResponsive, p->SetMenuButtonResponsive(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetMenuButtonVisible, p->SetMenuButtonVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetMinimizeButtonVisible, p->SetMinimizeButtonVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetMoveable, p->SetMoveable(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetSizeable, p->SetSizeable(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetSmallCaption, p->SetSmallCaption(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetTitleBarVisible, p->SetTitleBarVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Frame, SetTitle, p->SetTitle(luaL_checkstring(L, 2), luaL_optboolean(L, 3, 1) != 0))

#define M(name) {#name, Frame_##name}
static const luaL_Reg Framemeta[] = {
  M(Activate), M(CanChainKeysToParent), M(Close), M(CloseModal), M(DisableFadeEffect), M(GetBottomRightSize), M(GetCaptionHeight), M(GetClipToParent), M(GetCornerSize), M(GetDraggerSize), M(IsMinimized), M(IsMoveable), M(IsSizeable), M(IsSmallCaption), M(MoveToCenterOfScreen), M(PlaceUnderCursor), M(SetChainKeysToParent), M(SetClipToParent), M(SetCloseButtonVisible), M(SetDeleteSelfOnClose), M(SetMaximizeButtonVisible), M(SetMenuButtonResponsive), M(SetMenuButtonVisible), M(SetMinimizeButtonVisible), M(SetMoveable), M(SetSizeable), M(SetSmallCaption), M(SetTitle), M(SetTitleBarVisible),
  {NULL, NULL}
};
#undef M

static int luasrc_Frame (lua_State *L) {
  lua_State *pState = luasrc_panelstate(L);
  Panel *pParent = luaL_optparentpanel(L, 1);
  const char *pName = luaL_optstring(L, 2, NULL);
  bool bTaskbar = luaL_optboolean(L, 3, 1) != 0;
  lua_pushpanel(L, new LFrame(pParent, pName, bTaskbar, pState));
  return 1;
}

static const luaL_Reg Frame_funcs[] = {
  {"Frame", luasrc_Frame},
  {NULL, NULL}
};

/*
** Open Frame object
*/
LUALIB_API int luaopen_vgui_Frame (lua_State *L) {
  luasrc_newpanelclass(L, "Frame", Framemeta, "EditablePanel");
  lua_pop(L, 1);
  luaL_register(L, "vgui", Frame_funcs);
  lua_pop(L, 1);
  return 0;
}
