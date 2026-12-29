//===== Copyright © 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: VGUI panels in Lua.
//
// A panel value holds a vgui::PHandle, never a pointer, so a kept value of a
// deleted panel reads as INVALID_PANEL. Scripts may read any panel of the
// client DLL, but change only the panels they made themselves: the others are
// used by C++ code that does not expect them to move, run commands or be
// deleted under its feet.
//
//===========================================================================//

#ifndef LPANEL_H
#define LPANEL_H

#ifdef _WIN32
#pragma once
#endif

#include <vgui_controls/Panel.h>

/* type for Panel functions */
typedef vgui::Panel lua_Panel;

// Mixed into every panel class that scripts can create. The values a script
// stores on such a panel, and its methods, live in a table in that state.
class CLuaPanel
{
public:
	CLuaPanel( lua_State *L, vgui::Panel *pPanel );
	virtual ~CLuaPanel();

	lua_State		*m_lua_State;		// NULL once the state is closed
	int				m_nTableReference;
	vgui::Panel		*m_pLuaPanel;
};

// Call before a state is closed: its panels are detached and deleted.
void luasrc_releasepanels (lua_State *L);

/*
** access functions (stack -> C)
*/
// NULL if the value is not a panel or the panel has been deleted
LUA_API lua_Panel *(lua_topanel) (lua_State *L, int idx);

/*
** push functions (C -> stack)
*/
// the value gets the methods of the panel's class
LUA_API void  (lua_pushpanel) (lua_State *L, lua_Panel *pPanel);
LUA_API void  (lua_pushpanel) (lua_State *L, vgui::VPANEL panel);

LUALIB_API lua_Panel *(luaL_checkpanel) (lua_State *L, int narg);
LUALIB_API vgui::VPANEL (luaL_checkvpanel) (lua_State *L, int narg);
// a panel made by a script, which scripts may change
LUALIB_API lua_Panel *(luaL_checkscriptpanel) (lua_State *L, int narg);
// a panel scripts may put their panels in: their own and the Lua root panel
LUALIB_API lua_Panel *(luaL_checkparentpanel) (lua_State *L, int narg);
// the parent argument of a constructor, the Lua root panel by default
LUALIB_API lua_Panel *(luaL_optparentpanel) (lua_State *L, int narg);
// a new panel's state: coroutines may not outlive the panel
lua_State *luasrc_panelstate (lua_State *L);

// a file name scripts may read: relative, inside the search paths, with this
// extension
const char *luasrc_checkresourcepath (lua_State *L, int narg, const char *ext);
#define luaL_checkresourcepath luasrc_checkresourcepath

// Registers the metatable of a panel class. Methods not found in it are looked
// up in the class named base.
void luasrc_newpanelclass (lua_State *L, const char *name, const luaL_Reg *funcs, const char *base);

template< class T >
T *luaL_checkpanelclass (lua_State *L, int narg, const char *name)
{
	T *pPanel = dynamic_cast< T * >( lua_topanel( L, narg ) );
	if ( !pPanel )
		luaL_typerror( L, narg, name );
	return pPanel;
}

template< class T >
T *luaL_checkscriptclass (lua_State *L, int narg, const char *name)
{
	T *pPanel = luaL_checkpanelclass< T >( L, narg, name );
	if ( !dynamic_cast< CLuaPanel * >( static_cast< vgui::Panel * >( pPanel ) ) )
		luaL_argerror( L, narg, "this panel was not made by a script" );
	return pPanel;
}

// A method of class cls, p being the panel. SET changes it, GET only reads and
// leaves n results on the stack.
#define LUAPANEL_SET( cls, fn, ... ) \
  static int cls##_##fn (lua_State *L) { \
    cls *p = luaL_checkscriptclass< cls >(L, 1, #cls); \
    __VA_ARGS__; \
    return 0; \
  }

#define LUAPANEL_GET( cls, fn, n, ... ) \
  static int cls##_##fn (lua_State *L) { \
    cls *p = luaL_checkpanelclass< cls >(L, 1, #cls); \
    __VA_ARGS__; \
    return n; \
  }

#endif // LPANEL_H
