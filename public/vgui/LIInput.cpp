//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: the reading half of vgui::IInput in Lua, and the cursor position.
//          Scripts cannot take the modal surface or the focus away, and key and
//          button codes are range checked: they index arrays.
//
//===========================================================================//

#define lIInput_cpp

#include "cbase.h"
#include "vgui/IInput.h"
#include "vgui_controls/Controls.h"
#include "inputsystem/ButtonCode.h"
#include "lua.hpp"
#include "luasrclib.h"
#include <vgui_controls/lPanel.h>

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

static ButtonCode_t luaL_checkbuttoncode (lua_State *L, int narg) {
  int code = luaL_checkint(L, narg);
  luaL_argcheck(L, code > BUTTON_CODE_NONE && code < BUTTON_CODE_LAST, narg, "invalid key or button code");
  return (ButtonCode_t)code;
}

#define INPUT_QUERY(fn, type) \
  static int input_##fn (lua_State *L) { \
    lua_pushboolean(L, input()->fn((type)luaL_checkbuttoncode(L, 1))); \
    return 1; \
  }

INPUT_QUERY(IsKeyDown, KeyCode)
INPUT_QUERY(IsMouseDown, MouseCode)
INPUT_QUERY(WasKeyPressed, KeyCode)
INPUT_QUERY(WasKeyReleased, KeyCode)
INPUT_QUERY(WasKeyTyped, KeyCode)
INPUT_QUERY(WasMouseDoublePressed, MouseCode)
INPUT_QUERY(WasMousePressed, MouseCode)
INPUT_QUERY(WasMouseReleased, MouseCode)

static int input_GetCursorPos (lua_State *L) {
  int x, y;
  input()->GetCursorPosition(x, y);
  lua_pushinteger(L, x);
  lua_pushinteger(L, y);
  return 2;
}

static int input_SetCursorPos (lua_State *L) {
  int x = luaL_checkint(L, 1);
  int y = luaL_checkint(L, 2);
  input()->SetCursorPos(x, y);
  return 0;
}

static int input_GetFocus (lua_State *L) {
  lua_pushpanel(L, input()->GetFocus());
  return 1;
}

static int input_GetMouseOver (lua_State *L) {
  lua_pushpanel(L, input()->GetMouseOver());
  return 1;
}


static const luaL_Reg inputlib[] = {
  {"GetCursorPos",   input_GetCursorPos},
  {"GetCursorPosition",   input_GetCursorPos},
  {"GetFocus",   input_GetFocus},
  {"GetMouseOver",   input_GetMouseOver},
  {"IsKeyDown",   input_IsKeyDown},
  {"IsMouseDown",   input_IsMouseDown},
  {"SetCursorPos",   input_SetCursorPos},
  {"WasKeyPressed",   input_WasKeyPressed},
  {"WasKeyReleased",   input_WasKeyReleased},
  {"WasKeyTyped",   input_WasKeyTyped},
  {"WasMouseDoublePressed",   input_WasMouseDoublePressed},
  {"WasMousePressed",   input_WasMousePressed},
  {"WasMouseReleased",   input_WasMouseReleased},
  {NULL, NULL}
};


/*
** Open input library
*/
LUALIB_API int luaopen_input (lua_State *L) {
  luaL_register(L, LUA_INPUTLIBNAME, inputlib);
  return 1;
}
