//===== Copyright (c) 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: the drawing half of vgui::ISurface in Lua. A server can supply the
//          scripts that call this, so functions that manage panels, windows or
//          the frame are left out and every index and length is checked.
//
//===========================================================================//

#define LISurface_cpp

#include "cbase.h"
#include "vgui/ISurface.h"
#include "vgui/ILocalize.h"
#include "vgui_controls/Controls.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "vgui/LVGUI.h"
#include "vgui_controls/lPanel.h"
#include "lColor.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

using namespace vgui;

#define MAX_LUA_TEXT	2048

// converts into a stack buffer, longer strings are cut off
static const wchar_t *luaL_checkwidestring (lua_State *L, int narg, wchar_t *wide) {
  g_pVGuiLocalize->ConvertANSIToUnicode(luaL_checkstring(L, narg), wide, MAX_LUA_TEXT * sizeof(wchar_t));
  wide[MAX_LUA_TEXT - 1] = 0;
  return wide;
}

static int luaL_checktexture (lua_State *L, int narg) {
  int id = luaL_checkint(L, narg);
  luaL_argcheck(L, surface()->IsTextureIDValid(id), narg, "invalid texture id");
  return id;
}

#define SURFACE(fn, n, ...) \
  static int surface_##fn (lua_State *L) { \
    __VA_ARGS__; \
    return n; \
  }

static void PushInts (lua_State *L, int a, int b) {
  lua_pushinteger(L, a);
  lua_pushinteger(L, b);
}

SURFACE(AddBitmapFontFile, 1, lua_pushboolean(L, surface()->AddBitmapFontFile(luaL_checkresourcepath(L, 1, "vbf"))))
SURFACE(AddCustomFontFile, 1, const char *name = luaL_checkstring(L, 1); lua_pushboolean(L, surface()->AddCustomFontFile(name, luaL_checkresourcepath(L, 2, "ttf"))))
SURFACE(CreateFont, 1, lua_pushfont(L, surface()->CreateFont()))
SURFACE(CreateNewTextureID, 1, lua_pushinteger(L, surface()->CreateNewTextureID(luaL_optboolean(L, 1, 0) != 0)))
SURFACE(DrawFilledRect, 0, surface()->DrawFilledRect(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4)))
SURFACE(DrawFilledRectFade, 0, surface()->DrawFilledRectFade(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4), luaL_checkint(L, 5), luaL_checkint(L, 6), luaL_checkboolean(L, 7) != 0))
SURFACE(DrawFlushText, 0, surface()->DrawFlushText())
SURFACE(DrawGetAlphaMultiplier, 1, lua_pushnumber(L, surface()->DrawGetAlphaMultiplier()))
SURFACE(DrawGetTextPos, 2, int x; int y; surface()->DrawGetTextPos(x, y); PushInts(L, x, y))
SURFACE(DrawGetTextureId, 1, lua_pushinteger(L, surface()->DrawGetTextureId(luaL_checkstring(L, 1))))
SURFACE(DrawGetTextureSize, 2, int w = 0; int t = 0; surface()->DrawGetTextureSize(luaL_checktexture(L, 1), w, t); PushInts(L, w, t))
SURFACE(DrawLine, 0, surface()->DrawLine(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4)))
SURFACE(DrawOutlinedCircle, 0, int segments = luaL_checkint(L, 4); luaL_argcheck(L, segments > 0 && segments <= 512, 4, "out of range"); surface()->DrawOutlinedCircle(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), segments))
SURFACE(DrawOutlinedRect, 0, surface()->DrawOutlinedRect(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4)))
SURFACE(DrawSetAlphaMultiplier, 0, surface()->DrawSetAlphaMultiplier(luaL_checknumber(L, 1)))
SURFACE(DrawSetColor, 0, if (lua_gettop(L) == 1) surface()->DrawSetColor(luaL_checkcolor(L, 1)); else surface()->DrawSetColor(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4)))
SURFACE(DrawSetTextColor, 0, if (lua_gettop(L) == 1) surface()->DrawSetTextColor(luaL_checkcolor(L, 1)); else surface()->DrawSetTextColor(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4)))
SURFACE(DrawSetTextFont, 0, surface()->DrawSetTextFont(luaL_checkfont(L, 1)))
SURFACE(DrawSetTextPos, 0, surface()->DrawSetTextPos(luaL_checkint(L, 1), luaL_checkint(L, 2)))
SURFACE(DrawSetTextScale, 0, surface()->DrawSetTextScale(luaL_checknumber(L, 1), luaL_checknumber(L, 2)))
SURFACE(DrawSetTexture, 0, surface()->DrawSetTexture(luaL_checktexture(L, 1)))
SURFACE(DrawSetTextureFile, 0, int id = luaL_checktexture(L, 1); const char *name = luaL_checkstring(L, 2); luaL_argcheck(L, !Q_strstr(name, "..") && !Q_strstr(name, ":"), 2, "not a material name"); surface()->DrawSetTextureFile(id, name, luaL_checkint(L, 3), luaL_checkboolean(L, 4) != 0))
SURFACE(DrawTexturedRect, 0, surface()->DrawTexturedRect(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4)))
SURFACE(DrawTexturedSubRect, 0, surface()->DrawTexturedSubRect(luaL_checkint(L, 1), luaL_checkint(L, 2), luaL_checkint(L, 3), luaL_checkint(L, 4), luaL_checknumber(L, 5), luaL_checknumber(L, 6), luaL_checknumber(L, 7), luaL_checknumber(L, 8)))
SURFACE(GetBitmapFontName, 1, lua_pushstring(L, surface()->GetBitmapFontName(luaL_checkstring(L, 1))))
SURFACE(GetCharABCwide, 3, int a = 0; int b = 0; int c = 0; surface()->GetCharABCwide(luaL_checkfont(L, 1), luaL_checkint(L, 2), a, b, c); PushInts(L, a, b); lua_pushinteger(L, c))
SURFACE(GetCharacterWidth, 1, lua_pushinteger(L, surface()->GetCharacterWidth(luaL_checkfont(L, 1), luaL_checkint(L, 2))))
SURFACE(GetFontTall, 1, lua_pushinteger(L, surface()->GetFontTall(luaL_checkfont(L, 1))))
SURFACE(GetProportionalBase, 2, int w; int t; surface()->GetProportionalBase(w, t); PushInts(L, w, t))
SURFACE(GetResolutionKey, 1, lua_pushstring(L, surface()->GetResolutionKey()))
SURFACE(GetScreenSize, 2, int w; int t; surface()->GetScreenSize(w, t); PushInts(L, w, t))
SURFACE(GetWorkspaceBounds, 4, int x; int y; int w; int t; surface()->GetWorkspaceBounds(x, y, w, t); PushInts(L, x, y); PushInts(L, w, t))
SURFACE(IsCursorVisible, 1, lua_pushboolean(L, surface()->IsCursorVisible()))
SURFACE(IsFontAdditive, 1, lua_pushboolean(L, surface()->IsFontAdditive(luaL_checkfont(L, 1))))
SURFACE(IsTextureIDValid, 1, lua_pushboolean(L, surface()->IsTextureIDValid(luaL_checkint(L, 1))))
SURFACE(PlaySound, 0, const char *name = luaL_checkstring(L, 1); luaL_argcheck(L, !Q_strstr(name, "..") && !Q_strstr(name, ":"), 1, "not a sound name"); surface()->PlaySound(name))
SURFACE(SurfaceGetCursorPos, 2, int x; int y; surface()->SurfaceGetCursorPos(x, y); PushInts(L, x, y))

static int surface_DrawPrintText (lua_State *L) {
  wchar_t wide[MAX_LUA_TEXT];
  luaL_checkwidestring(L, 1, wide);
  surface()->DrawPrintText(wide, wcslen(wide), (FontDrawType_t)luaL_optint(L, 3, FONT_DRAW_DEFAULT));
  return 0;
}

static int surface_GetTextSize (lua_State *L) {
  wchar_t wide[MAX_LUA_TEXT];
  HFont font = luaL_checkfont(L, 1);
  luaL_checkwidestring(L, 2, wide);
  int w = 0, t = 0;
  surface()->GetTextSize(font, wide, w, t);
  PushInts(L, w, t);
  return 2;
}

static int surface_GetFontAscent (lua_State *L) {
  wchar_t wide[MAX_LUA_TEXT];
  HFont font = luaL_checkfont(L, 1);
  luaL_checkwidestring(L, 2, wide);
  lua_pushinteger(L, surface()->GetFontAscent(font, wide[0]));
  return 1;
}

static int surface_SetFontGlyphSet (lua_State *L) {
  HFont font = luaL_checkfont(L, 1);
  luaL_argcheck(L, font != INVALID_FONT, 1, "invalid font");
  const char *name = luaL_checkstring(L, 2);
  int tall = luaL_checkint(L, 3);
  int blur = luaL_checkint(L, 5);
  luaL_argcheck(L, tall >= 0 && tall <= 256, 3, "out of range");
  luaL_argcheck(L, blur >= 0 && blur <= 64, 5, "out of range");
  lua_pushboolean(L, surface()->SetFontGlyphSet(font, name, tall, luaL_checkint(L, 4), blur, luaL_checkint(L, 6), luaL_checkint(L, 7), luaL_optint(L, 8, 0), luaL_optint(L, 9, 0)));
  return 1;
}

#define M(name) {#name, surface_##name}
static const luaL_Reg surfacelib[] = {
  M(AddBitmapFontFile), M(AddCustomFontFile), M(CreateFont), M(CreateNewTextureID), M(DrawFilledRect), M(DrawFilledRectFade), M(DrawFlushText), M(DrawGetAlphaMultiplier), M(DrawGetTextPos), M(DrawGetTextureId), M(DrawGetTextureSize), M(DrawLine), M(DrawOutlinedCircle), M(DrawOutlinedRect), M(DrawPrintText), M(DrawSetAlphaMultiplier), M(DrawSetColor), M(DrawSetTextColor), M(DrawSetTextFont), M(DrawSetTextPos), M(DrawSetTextScale), M(DrawSetTexture), M(DrawSetTextureFile), M(DrawTexturedRect), M(DrawTexturedSubRect), M(GetBitmapFontName), M(GetCharABCwide), M(GetCharacterWidth), M(GetFontAscent), M(GetFontTall), M(GetProportionalBase), M(GetResolutionKey), M(GetScreenSize), M(GetTextSize), M(GetWorkspaceBounds), M(IsCursorVisible), M(IsFontAdditive), M(IsTextureIDValid), M(PlaySound), M(SetFontGlyphSet), M(SurfaceGetCursorPos),
  {NULL, NULL}
};
#undef M

/*
** Open surface library
*/
LUALIB_API int luaopen_surface (lua_State *L) {
  luaL_register(L, LUA_SURFACELIBNAME, surfacelib);
  return 1;
}
