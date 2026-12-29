//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: the methods of EditablePanel, which frames and pages share. See
//          lPanel.h for what scripts may change.
//
//===========================================================================//

#define leditablepanel_cpp

#include "cbase.h"
#include <vgui_controls/EditablePanel.h>
#include "luamanager.h"
#include "luasrclib.h"
#include <vgui_controls/lPanel.h>
#include <vgui/lvgui.h>

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

// The controls a resource file makes can carry addresses to open or commands to
// send, so only files of the game itself are loaded, never downloaded ones.
static int EditablePanel_LoadControlSettings (lua_State *L) {
  EditablePanel *p = luaL_checkscriptclass<EditablePanel>(L, 1, "EditablePanel");
  p->LoadControlSettings(luaL_checkresourcepath(L, 2, "res"), "MOD");
  return 0;
}

static int EditablePanel_SetDialogVariable (lua_State *L) {
  EditablePanel *p = luaL_checkscriptclass<EditablePanel>(L, 1, "EditablePanel");
  const char *pName = luaL_checkstring(L, 2);
  if (lua_type(L, 3) == LUA_TNUMBER)
    p->SetDialogVariable(pName, (float)lua_tonumber(L, 3));
  else
    p->SetDialogVariable(pName, luaL_checkstring(L, 3));
  return 0;
}

LUAPANEL_GET(EditablePanel, GetControlInt, 1, lua_pushinteger(L, p->GetControlInt(luaL_checkstring(L, 2), luaL_checkint(L, 3))))
LUAPANEL_GET(EditablePanel, GetControlString, 1, lua_pushstring(L, p->GetControlString(luaL_checkstring(L, 2), luaL_optstring(L, 3, ""))))
LUAPANEL_SET(EditablePanel, SetControlEnabled, p->SetControlEnabled(luaL_checkstring(L, 2), luaL_checkboolean(L, 3) != 0))
LUAPANEL_SET(EditablePanel, SetControlInt, p->SetControlInt(luaL_checkstring(L, 2), luaL_checkint(L, 3)))
LUAPANEL_SET(EditablePanel, SetControlString, p->SetControlString(luaL_checkstring(L, 2), luaL_checkstring(L, 3)))
LUAPANEL_SET(EditablePanel, SetControlVisible, p->SetControlVisible(luaL_checkstring(L, 2), luaL_checkboolean(L, 3) != 0))

#define M(name) {#name, EditablePanel_##name}
static const luaL_Reg EditablePanelmeta[] = {
  M(GetControlInt), M(GetControlString), M(LoadControlSettings), M(SetControlEnabled), M(SetControlInt),
  M(SetControlString), M(SetControlVisible), M(SetDialogVariable),
  {NULL, NULL}
};
#undef M

/*
** Open EditablePanel object
*/
LUALIB_API int luaopen_EditablePanel (lua_State *L) {
  luasrc_newpanelclass(L, "EditablePanel", EditablePanelmeta, "Panel");
  lua_pop(L, 1);
  return 0;
}
