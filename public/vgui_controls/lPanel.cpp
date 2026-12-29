//===== Copyright © 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: VGUI panels in Lua, see lPanel.h.
//
//===========================================================================//

#define lpanel_cpp

#include "cbase.h"
#include <vgui/IVGui.h>
#include <vgui/IPanel.h>
#include <vgui_controls/Controls.h>
#include <vgui_controls/PHandle.h>
#include <vgui_controls/Button.h>
#include <vgui_controls/CheckButton.h>
#include <vgui_controls/EditablePanel.h>
#include <vgui_controls/Frame.h>
#include <vgui_controls/PropertyDialog.h>
#include <vgui_controls/PropertyPage.h>
#include <vgui_controls/RichText.h>
#include <vgui_controls/TextEntry.h>
#include "luamanager.h"
#include "luasrclib.h"
#include "vgui_int.h"
#include "lPanel.h"
#include "lColor.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

// registry keys, the underscore keeps them out of the client states' _R
#define PANEL_METATABLES	"_PanelMetas"
#define PANEL_EQ			"_PanelEq"

// never destroyed, panels can outlive the static objects
static CUtlVector< CLuaPanel * > &ScriptPanels (void) {
  static CUtlVector< CLuaPanel * > *pPanels = new CUtlVector< CLuaPanel * >;
  return *pPanels;
}

static bool SameState (lua_State *a, lua_State *b) {
  return a && b && lua_topointer(a, LUA_REGISTRYINDEX) == lua_topointer(b, LUA_REGISTRYINDEX);
}

CLuaPanel::CLuaPanel( lua_State *L, Panel *pPanel )
{
	m_lua_State = L;
	m_nTableReference = LUA_NOREF;
	m_pLuaPanel = pPanel;
	ScriptPanels().AddToTail( this );
}

CLuaPanel::~CLuaPanel()
{
	if ( m_lua_State )
		luaL_unref( m_lua_State, LUA_REGISTRYINDEX, m_nTableReference );
	ScriptPanels().FindAndRemove( this );
}

// Deleted right away: on quit no frame runs before the UI is torn down, so a
// panel only marked for deletion would still be there. Never called from a panel
// method.
void luasrc_releasepanels (lua_State *L) {
  CUtlVector< CLuaPanel * > &panels = ScriptPanels();
  for (;;) {
    // deleting a panel deletes its children, so look again every time
    int i = panels.Count() - 1;
    while (i >= 0 && !SameState(panels[i]->m_lua_State, L))
      i--;
    if (i < 0)
      return;
    CLuaPanel *pScript = panels[i];
    pScript->m_lua_State = NULL;
    pScript->m_nTableReference = LUA_NOREF;
    Panel *pPanel = pScript->m_pLuaPanel;
    pPanel->SetVisible(false);
    pPanel->SetMouseInputEnabled(false);
    pPanel->SetKeyBoardInputEnabled(false);
    ipanel()->DeletePanel(pPanel->GetVPanel());
  }
}

lua_State *luasrc_panelstate (lua_State *L_) {
  return SameState(L_, LGameUI) ? LGameUI : L;
}


/*
** access functions (stack -> C)
*/


LUA_API lua_Panel *lua_topanel (lua_State *L, int idx) {
  // the metatable has to be one of ours: scripts can make userdata with their
  // own metatables with newproxy
  PHandle *phPanel = (PHandle *)lua_touserdata(L, idx);
  if (!phPanel || lua_type(L, idx) != LUA_TUSERDATA || lua_objlen(L, idx) != sizeof( PHandle ) || !lua_getmetatable(L, idx))
    return NULL;
  lua_getfield(L, LUA_REGISTRYINDEX, PANEL_METATABLES);
  bool bPanel = false;
  if (lua_istable(L, -1)) {
    lua_pushvalue(L, -2);
    lua_rawget(L, -2);
    bPanel = lua_toboolean(L, -1) != 0;
    lua_pop(L, 1);
  }
  lua_pop(L, 2);
  return bPanel ? phPanel->Get() : NULL;
}



/*
** push functions (C -> stack)
*/


// the metatable of the most derived class that has bindings in this state
static void PushPanelMetatable (lua_State *L, Panel *pPanel) {
  const char *names[4];
  int n = 0;
  if (dynamic_cast<TextEntry *>(pPanel))
    names[n++] = "TextEntry";
  if (dynamic_cast<RichText *>(pPanel))
    names[n++] = "RichText";
  if (dynamic_cast<PropertyDialog *>(pPanel))
    names[n++] = "PropertyDialog";
  if (dynamic_cast<Frame *>(pPanel))
    names[n++] = "Frame";
  if (dynamic_cast<PropertyPage *>(pPanel))
    names[n++] = "PropertyPage";
  if (dynamic_cast<CheckButton *>(pPanel))
    names[n++] = "CheckButton";
  else if (dynamic_cast<Button *>(pPanel))
    names[n++] = "Button";
  else if (dynamic_cast<EditablePanel *>(pPanel))
    names[n++] = "EditablePanel";
  for (int i = 0; i < n; i++) {
    luaL_getmetatable(L, names[i]);
    if (lua_istable(L, -1))
      return;
    lua_pop(L, 1);
  }
  luaL_getmetatable(L, "Panel");
}

LUA_API void lua_pushpanel (lua_State *L, Panel *pPanel) {
  PHandle *phPanel = (PHandle *)lua_newuserdata(L, sizeof( PHandle ));
  new (phPanel) PHandle;
  phPanel->Set(pPanel);
  PushPanelMetatable(L, pPanel);
  lua_setmetatable(L, -2);
}


LUA_API void lua_pushpanel (lua_State *L, VPANEL panel) {
  // NULL for the panels of other DLLs, which then read as INVALID_PANEL
  Panel *pPanel = panel ? ipanel()->GetPanel(panel, GetControlsModuleName()) : NULL;
  lua_pushpanel(L, pPanel);
}


LUALIB_API lua_Panel *luaL_checkpanel (lua_State *L, int narg) {
  lua_Panel *d = lua_topanel(L, narg);
  if (d == NULL)
    luaL_argerror(L, narg, "Panel expected, got INVALID_PANEL");
  return d;
}


LUALIB_API VPANEL luaL_checkvpanel (lua_State *L, int narg) {
  return luaL_checkpanel(L, narg)->GetVPanel();
}


LUALIB_API lua_Panel *luaL_checkscriptpanel (lua_State *L, int narg) {
  return luaL_checkscriptclass<Panel>(L, narg, "Panel");
}


LUALIB_API lua_Panel *luaL_checkparentpanel (lua_State *L, int narg) {
  Panel *pPanel = luaL_checkpanel(L, narg);
  if (dynamic_cast<CLuaPanel *>(pPanel) || pPanel == VGui_GetClientLuaRootPanel() ||
      (SameState(L, LGameUI) && pPanel == VGui_GetGameUIPanel()))
    return pPanel;
  luaL_argerror(L, narg, "panels can only be put in the Lua root panel or in panels made by scripts");
  return NULL;
}


LUALIB_API lua_Panel *luaL_optparentpanel (lua_State *L, int narg) {
  if (!lua_isnoneornil(L, narg))
    return luaL_checkparentpanel(L, narg);
  Panel *pRoot = VGui_GetClientLuaRootPanel();
  if (!pRoot)
    luaL_error(L, "there is no panel to put new panels in yet");
  return pRoot;
}


const char *luasrc_checkresourcepath (lua_State *L, int narg, const char *ext) {
  const char *path = luaL_checkstring(L, narg);
  const char *end = V_GetFileExtension(path);
  bool ok = !Q_strstr(path, "..") && !Q_strstr(path, ":") && path[0] != '/' && path[0] != '\\' &&
            end && !Q_stricmp(end, ext);
  luaL_argcheck(L, ok, narg, "not a file of the game");
  return path;
}


/*
** metamethods, shared by all panel classes
*/


static int Panel___index (lua_State *L) {
  Panel *pPanel = lua_topanel(L, 1);
  if (pPanel == NULL)
    return luaL_error(L, "attempt to index an INVALID_PANEL");
  CLuaPanel *pScript = dynamic_cast<CLuaPanel *>(pPanel);
  if (pScript && pScript->m_nTableReference != LUA_NOREF && SameState(L, pScript->m_lua_State)) {
    lua_rawgeti(L, LUA_REGISTRYINDEX, pScript->m_nTableReference);
    lua_pushvalue(L, 2);
    lua_rawget(L, -2);
    if (!lua_isnil(L, -1))
      return 1;
    lua_pop(L, 2);
  }
  if (!lua_getmetatable(L, 1))
    return 0;
  for (;;) {
    lua_pushvalue(L, 2);
    lua_rawget(L, -2);
    if (!lua_isnil(L, -1))
      return 1;
    lua_pop(L, 1);
    lua_pushliteral(L, "__base");
    lua_rawget(L, -2);
    if (lua_type(L, -1) != LUA_TSTRING)
      return 0;
    lua_rawget(L, LUA_REGISTRYINDEX);
    if (!lua_istable(L, -1))
      return 0;
    lua_remove(L, -2);
  }
}

// the script's table of a panel, made on first use. Leaves it on the stack.
static void PushRefTable (lua_State *L, Panel *pPanel) {
  CLuaPanel *pScript = dynamic_cast<CLuaPanel *>(pPanel);
  if (!pScript || !SameState(L, pScript->m_lua_State))
    luaL_error(L, "attempt to index a panel not made by a script");
  if (pScript->m_nTableReference == LUA_NOREF) {
    lua_newtable(L);
    pScript->m_nTableReference = luaL_ref(L, LUA_REGISTRYINDEX);
  }
  lua_rawgeti(L, LUA_REGISTRYINDEX, pScript->m_nTableReference);
}

static int Panel___newindex (lua_State *L) {
  Panel *pPanel = lua_topanel(L, 1);
  if (pPanel == NULL)
    return luaL_error(L, "attempt to index an INVALID_PANEL");
  lua_settop(L, 3);
  PushRefTable(L, pPanel);
  lua_pushvalue(L, 2);
  lua_pushvalue(L, 3);
  lua_rawset(L, -3);
  return 0;
}

static int Panel___eq (lua_State *L) {
  lua_pushboolean(L, lua_topanel(L, 1) == lua_topanel(L, 2));
  return 1;
}

static int Panel___tostring (lua_State *L) {
  Panel *pPanel = lua_topanel(L, 1);
  if (pPanel == NULL)
    lua_pushliteral(L, "INVALID_PANEL");
  else {
    const char *pName = pPanel->GetName();
    lua_pushfstring(L, "Panel: \"%s\"", pName[0] ? pName : "(no name)");
  }
  return 1;
}


// leaves the metatable on the stack
void luasrc_newpanelclass (lua_State *L, const char *name, const luaL_Reg *funcs, const char *base) {
  luaL_newmetatable(L, name);
  luaL_register(L, NULL, funcs);
  lua_pushliteral(L, "panel");
  lua_setfield(L, -2, "__type");
  if (base) {
    lua_pushstring(L, base);
    lua_setfield(L, -2, "__base");
  }
  lua_pushcfunction(L, Panel___index);
  lua_setfield(L, -2, "__index");
  lua_pushcfunction(L, Panel___newindex);
  lua_setfield(L, -2, "__newindex");
  lua_pushcfunction(L, Panel___tostring);
  lua_setfield(L, -2, "__tostring");
  // == only calls __eq when both values have the very same function
  lua_getfield(L, LUA_REGISTRYINDEX, PANEL_EQ);
  if (lua_isnil(L, -1)) {
    lua_pop(L, 1);
    lua_pushcfunction(L, Panel___eq);
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, PANEL_EQ);
  }
  lua_setfield(L, -2, "__eq");
  lua_getfield(L, LUA_REGISTRYINDEX, PANEL_METATABLES);
  if (lua_isnil(L, -1)) {
    lua_pop(L, 1);
    lua_newtable(L);
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, PANEL_METATABLES);
  }
  lua_pushvalue(L, -2);
  lua_pushboolean(L, 1);
  lua_rawset(L, -3);
  lua_pop(L, 1);
}


/*
** Panel methods
*/


static void PushInts (lua_State *L, int a, int b) {
  lua_pushinteger(L, a);
  lua_pushinteger(L, b);
}

static void PushInts (lua_State *L, int a, int b, int c, int d) {
  PushInts(L, a, b);
  PushInts(L, c, d);
}

LUAPANEL_GET(Panel, GetAlpha, 1, lua_pushinteger(L, p->GetAlpha()))
LUAPANEL_GET(Panel, GetBgColor, 1, lua_pushcolor(L, p->GetBgColor()))
LUAPANEL_GET(Panel, GetBounds, 4, int x; int y; int w; int t; p->GetBounds(x, y, w, t); PushInts(L, x, y, w, t))
LUAPANEL_GET(Panel, GetChildCount, 1, lua_pushinteger(L, p->GetChildCount()))
LUAPANEL_GET(Panel, GetClassName, 1, lua_pushstring(L, p->GetClassName()))
LUAPANEL_GET(Panel, GetClipRect, 4, int x0; int y0; int x1; int y1; p->GetClipRect(x0, y0, x1, y1); PushInts(L, x0, y0, x1, y1))
LUAPANEL_GET(Panel, GetDescription, 1, lua_pushstring(L, p->GetDescription()))
LUAPANEL_GET(Panel, GetFgColor, 1, lua_pushcolor(L, p->GetFgColor()))
LUAPANEL_GET(Panel, GetInset, 4, int l; int t; int r; int b; p->GetInset(l, t, r, b); PushInts(L, l, t, r, b))
LUAPANEL_GET(Panel, GetMinimumSize, 2, int w; int t; p->GetMinimumSize(w, t); PushInts(L, w, t))
LUAPANEL_GET(Panel, GetModuleName, 1, lua_pushstring(L, p->GetModuleName()))
LUAPANEL_GET(Panel, GetName, 1, lua_pushstring(L, p->GetName()))
LUAPANEL_GET(Panel, GetPaintSize, 2, int w; int t; p->GetPaintSize(w, t); PushInts(L, w, t))
LUAPANEL_GET(Panel, GetPanelBaseClassName, 1, lua_pushstring(L, p->GetPanelBaseClassName()))
LUAPANEL_GET(Panel, GetPanelClassName, 1, lua_pushstring(L, p->GetPanelClassName()))
LUAPANEL_GET(Panel, GetParent, 1, lua_pushpanel(L, p->GetParent()))
LUAPANEL_GET(Panel, GetPos, 2, int x; int y; p->GetPos(x, y); PushInts(L, x, y))
LUAPANEL_GET(Panel, GetSize, 2, int w; int t; p->GetSize(w, t); PushInts(L, w, t))
LUAPANEL_GET(Panel, GetTabPosition, 1, lua_pushinteger(L, p->GetTabPosition()))
LUAPANEL_GET(Panel, GetTall, 1, lua_pushinteger(L, p->GetTall()))
LUAPANEL_GET(Panel, GetVPanel, 1, lua_pushpanel(L, p->GetVPanel()))
LUAPANEL_GET(Panel, GetVParent, 1, lua_pushpanel(L, p->GetVParent()))
LUAPANEL_GET(Panel, GetWide, 1, lua_pushinteger(L, p->GetWide()))
LUAPANEL_GET(Panel, GetZPos, 1, lua_pushinteger(L, p->GetZPos()))
LUAPANEL_GET(Panel, HasFocus, 1, lua_pushboolean(L, p->HasFocus()))
LUAPANEL_GET(Panel, IsAutoDeleteSet, 1, lua_pushboolean(L, p->IsAutoDeleteSet()))
LUAPANEL_GET(Panel, IsCursorOver, 1, lua_pushboolean(L, p->IsCursorOver()))
LUAPANEL_GET(Panel, IsEnabled, 1, lua_pushboolean(L, p->IsEnabled()))
LUAPANEL_GET(Panel, IsKeyBoardInputEnabled, 1, lua_pushboolean(L, p->IsKeyBoardInputEnabled()))
LUAPANEL_GET(Panel, IsLayoutInvalid, 1, lua_pushboolean(L, p->IsLayoutInvalid()))
LUAPANEL_GET(Panel, IsMouseInputEnabled, 1, lua_pushboolean(L, p->IsMouseInputEnabled()))
LUAPANEL_GET(Panel, IsOpaque, 1, lua_pushboolean(L, p->IsOpaque()))
LUAPANEL_GET(Panel, IsPopup, 1, lua_pushboolean(L, p->IsPopup()))
LUAPANEL_GET(Panel, IsProportional, 1, lua_pushboolean(L, p->IsProportional()))
LUAPANEL_GET(Panel, IsVisible, 1, lua_pushboolean(L, p->IsVisible()))
LUAPANEL_GET(Panel, IsWithin, 1, lua_pushboolean(L, p->IsWithin(luaL_checkint(L, 2), luaL_checkint(L, 3))))
LUAPANEL_GET(Panel, FindChildByName, 1, lua_pushpanel(L, p->FindChildByName(luaL_checkstring(L, 2), luaL_optboolean(L, 3, 0) != 0)))
LUAPANEL_GET(Panel, FindChildIndexByName, 1, lua_pushinteger(L, p->FindChildIndexByName(luaL_checkstring(L, 2))))
LUAPANEL_GET(Panel, LocalToScreen, 2, int x = luaL_checkint(L, 2); int y = luaL_checkint(L, 3); p->LocalToScreen(x, y); PushInts(L, x, y))
LUAPANEL_GET(Panel, ScreenToLocal, 2, int x = luaL_checkint(L, 2); int y = luaL_checkint(L, 3); p->ScreenToLocal(x, y); PushInts(L, x, y))

static int Panel_GetChild (lua_State *L) {
  Panel *p = luaL_checkpanel(L, 1);
  int i = luaL_checkint(L, 2);
  lua_pushpanel(L, (i >= 0 && i < p->GetChildCount()) ? p->GetChild(i) : NULL);
  return 1;
}

// not Panel::FindSiblingByName: that reads the name of siblings made by other
// DLLs, which have no panel here
static int Panel_FindSiblingByName (lua_State *L) {
  Panel *p = luaL_checkpanel(L, 1);
  const char *name = luaL_checkstring(L, 2);
  VPANEL parent = p->GetVParent();
  Panel *pFound = NULL;
  for (int i = 0; parent && !pFound && i < ipanel()->GetChildCount(parent); i++) {
    Panel *pSibling = ipanel()->GetPanel(ipanel()->GetChild(parent, i), GetControlsModuleName());
    if (pSibling && !Q_stricmp(pSibling->GetName(), name))
      pFound = pSibling;
  }
  lua_pushpanel(L, pFound);
  return 1;
}

static int Panel_GetRefTable (lua_State *L) {
  PushRefTable(L, luaL_checkpanel(L, 1));
  return 1;
}

LUAPANEL_SET(Panel, AddActionSignalTarget, p->AddActionSignalTarget(luaL_checkparentpanel(L, 2)))
LUAPANEL_SET(Panel, RemoveActionSignalTarget, p->RemoveActionSignalTarget(luaL_checkpanel(L, 2)))
// deleted at the end of the frame, a panel may delete itself from its methods
LUAPANEL_SET(Panel, DeletePanel, p->MarkForDeletion())
LUAPANEL_SET(Panel, MarkForDeletion, p->MarkForDeletion())
LUAPANEL_SET(Panel, DisableMouseInputForThisPanel, p->DisableMouseInputForThisPanel(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, DrawBox, p->DrawBox(luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4), luaL_checkint(L, 5), luaL_checkcolor(L, 6), luaL_checknumber(L, 7), luaL_optboolean(L, 8, 0) != 0))
LUAPANEL_SET(Panel, DrawHollowBox, p->DrawHollowBox(luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4), luaL_checkint(L, 5), luaL_checkcolor(L, 6), luaL_checknumber(L, 7)))
LUAPANEL_SET(Panel, InvalidateLayout, p->InvalidateLayout(luaL_optboolean(L, 2, 0) != 0, luaL_optboolean(L, 3, 0) != 0))
LUAPANEL_SET(Panel, MakePopup, p->MakePopup(luaL_optboolean(L, 2, 1) != 0, luaL_optboolean(L, 3, 0) != 0))
LUAPANEL_SET(Panel, MakeReadyForUse, p->MakeReadyForUse())
LUAPANEL_SET(Panel, MoveToFront, p->MoveToFront())
LUAPANEL_SET(Panel, OnCommand, p->OnCommand(luaL_checkstring(L, 2)))
LUAPANEL_SET(Panel, Repaint, p->Repaint())
LUAPANEL_SET(Panel, RequestFocus, p->RequestFocus(luaL_optint(L, 2, 0)))
LUAPANEL_SET(Panel, SetAlpha, p->SetAlpha(luaL_checkint(L, 2)))
LUAPANEL_SET(Panel, SetAutoDelete, p->SetAutoDelete(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetBgColor, p->SetBgColor(luaL_checkcolor(L, 2)))
LUAPANEL_SET(Panel, SetBounds, p->SetBounds(luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4), luaL_checkint(L, 5)))
LUAPANEL_SET(Panel, SetEnabled, p->SetEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetFgColor, p->SetFgColor(luaL_checkcolor(L, 2)))
LUAPANEL_SET(Panel, SetKeyBoardInputEnabled, p->SetKeyBoardInputEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetMinimumSize, p->SetMinimumSize(luaL_checkint(L, 2), luaL_checkint(L, 3)))
LUAPANEL_SET(Panel, SetMouseInputEnabled, p->SetMouseInputEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetName, p->SetName(luaL_checkstring(L, 2)))
LUAPANEL_SET(Panel, SetPaintBackgroundEnabled, p->SetPaintBackgroundEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetPaintBackgroundType, p->SetPaintBackgroundType(luaL_checkint(L, 2)))
LUAPANEL_SET(Panel, SetPaintBorderEnabled, p->SetPaintBorderEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetPaintEnabled, p->SetPaintEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetPos, p->SetPos(luaL_checkint(L, 2), luaL_checkint(L, 3)))
LUAPANEL_SET(Panel, SetPostChildPaintEnabled, p->SetPostChildPaintEnabled(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetProportional, p->SetProportional(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetScheme, p->SetScheme(luaL_checkstring(L, 2)))
LUAPANEL_SET(Panel, SetSize, p->SetSize(luaL_checkint(L, 2), luaL_checkint(L, 3)))
LUAPANEL_SET(Panel, SetTabPosition, p->SetTabPosition(luaL_checkint(L, 2)))
LUAPANEL_SET(Panel, SetTall, p->SetTall(luaL_checkint(L, 2)))
LUAPANEL_SET(Panel, SetVisible, p->SetVisible(luaL_checkboolean(L, 2) != 0))
LUAPANEL_SET(Panel, SetWide, p->SetWide(luaL_checkint(L, 2)))
LUAPANEL_SET(Panel, SetZPos, p->SetZPos(luaL_checkint(L, 2)))

static int Panel_SetParent (lua_State *L) {
  Panel *p = luaL_checkscriptpanel(L, 1);
  Panel *pParent = luaL_checkparentpanel(L, 2);
  for (Panel *up = pParent; up; up = up->GetParent())
    luaL_argcheck(L, up != p, 2, "a panel cannot be put inside itself");
  p->SetParent(pParent);
  return 0;
}


#define M(name) {#name, Panel_##name}
static const luaL_Reg Panelmeta[] = {
  M(AddActionSignalTarget), M(DeletePanel), M(DisableMouseInputForThisPanel), M(DrawBox), M(DrawHollowBox),
  M(FindChildByName), M(FindChildIndexByName), M(FindSiblingByName), M(GetAlpha), M(GetBgColor), M(GetBounds),
  M(GetChild), M(GetChildCount), M(GetClassName), M(GetClipRect), M(GetDescription), M(GetFgColor), M(GetInset),
  M(GetMinimumSize), M(GetModuleName), M(GetName), M(GetPaintSize), M(GetPanelBaseClassName),
  M(GetPanelClassName), M(GetParent), M(GetPos), M(GetRefTable), M(GetSize), M(GetTabPosition), M(GetTall),
  M(GetVPanel), M(GetVParent), M(GetWide), M(GetZPos), M(HasFocus), M(InvalidateLayout), M(IsAutoDeleteSet),
  M(IsCursorOver), M(IsEnabled), M(IsKeyBoardInputEnabled), M(IsLayoutInvalid), M(IsMouseInputEnabled),
  M(IsOpaque), M(IsPopup), M(IsProportional), M(IsVisible), M(IsWithin), M(LocalToScreen), M(MakePopup),
  M(MakeReadyForUse), M(MarkForDeletion), M(MoveToFront), M(OnCommand), M(RemoveActionSignalTarget), M(Repaint),
  M(RequestFocus), M(ScreenToLocal), M(SetAlpha), M(SetAutoDelete), M(SetBgColor), M(SetBounds), M(SetEnabled),
  M(SetFgColor), M(SetKeyBoardInputEnabled), M(SetMinimumSize), M(SetMouseInputEnabled), M(SetName),
  M(SetPaintBackgroundEnabled), M(SetPaintBackgroundType), M(SetPaintBorderEnabled), M(SetPaintEnabled),
  M(SetParent), M(SetPos), M(SetPostChildPaintEnabled), M(SetProportional), M(SetScheme), M(SetSize),
  M(SetTabPosition), M(SetTall), M(SetVisible), M(SetWide), M(SetZPos),
  {NULL, NULL}
};
#undef M


static int luasrc_VGui_GetGameUIPanel (lua_State *L) {
  lua_pushpanel(L, VGui_GetGameUIPanel());
  return 1;
}

static int luasrc_VGui_GetClientLuaRootPanel (lua_State *L) {
  lua_pushpanel(L, VGui_GetClientLuaRootPanel());
  return 1;
}


static const luaL_Reg Panel_funcs[] = {
  {"VGui_GetGameUIPanel", luasrc_VGui_GetGameUIPanel},
  {"VGui_GetClientLuaRootPanel", luasrc_VGui_GetClientLuaRootPanel},
  {NULL, NULL}
};


/*
** Open Panel object
*/
LUALIB_API int luaopen_Panel (lua_State *L) {
  luasrc_newpanelclass(L, "Panel", Panelmeta, NULL);
  lua_pop(L, 1);
  luaL_register(L, "_G", Panel_funcs);
  lua_pop(L, 1);
  // INVALID_PANEL, because NULL has already been assigned as an entity
  lua_pushpanel(L, (Panel *)NULL);
  lua_setglobal(L, "INVALID_PANEL");
  return 0;
}
