//===== Copyright © 1996-2005, Valve Corporation, All rights reserved. ======//
//
// Purpose: Contains the implementation of Lua for scripting.
//
//===========================================================================//

#include "cbase.h"
#include "filesystem.h"
#ifndef CLIENT_DLL
#include "basescriptedtrigger.h"
#include "basescripted.h"
#include "weapon_hl2mpbase_scriptedweapon.h"
#endif
#include "lbaseentity_shared.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "lualog.h"
#include "tier1/LKeyValues.h"
#include "licvar.h"
#ifdef CLIENT_DLL
#include "luasandbox.h"
#include <vgui_controls/lPanel.h>
#endif

#ifdef HL2SB
#include "sb_http.h"
#include "sb_extras_core.h"
#endif

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

ConVar gamemode( "gamemode", "sandbox", FCVAR_ARCHIVE | FCVAR_REPLICATED );
static char contentSearchPath[MAX_PATH];	// of the active gamemode, absolute

// LuaBitOp (lua-5.1.5/src/LuaBitOp-1.0.2/bit.c)
extern "C" int luaopen_bit (lua_State *L);

static void luasrc_openbit (lua_State *L) {
  lua_pushcfunction(L, luaopen_bit);
  lua_pushstring(L, "bit");
  lua_call(L, 1, 0);
}

// client and server share the value, the one DLL or the other registers first
static ConVar lua_debug_log( "lua_debug_log", "1", 0, "Write Lua output, errors and script runs to lua_debug.log in the game folder." );

#ifdef CLIENT_DLL
// Tells the two client states apart. Coroutines share their state's registry.
static const void *s_pGameUIRegistry = NULL;
#endif

static const char *luasrc_logtag (lua_State *L) {
#ifdef CLIENT_DLL
  if (L && s_pGameUIRegistry && lua_topointer(L, LUA_REGISTRYINDEX) == s_pGameUIRegistry)
    return "gameui";
  return "client";
#else
  return "server";
#endif
}

void luasrc_log (lua_State *L, const char *format, ...) {
  if (!lua_debug_log.GetBool())
    return;
  char text[4096];
  va_list args;
  va_start(args, format);
  Q_vsnprintf(text, sizeof( text ), format, args);
  va_end(args);

  static bool bDirectorySet = false;
  if (!bDirectorySet) {
    bDirectorySet = true;
#ifdef CLIENT_DLL
    lualog_SetDirectory(engine->GetGameDirectory());
#else
    char gamePath[256];
    engine->GetGameDir( gamePath, sizeof( gamePath ) );
    lualog_SetDirectory(gamePath);
#endif
  }
  lualog_Write(luasrc_logtag(L), text);
}

// A hook or method that fails on every call must not fill the console and the
// log: each message from such a call is reported this many times.
#define LUA_MAX_REPEATS		3
#define LUA_MAX_MESSAGES	64

static unsigned int s_MessageHashes[ LUA_MAX_MESSAGES ];
static int s_MessageCounts[ LUA_MAX_MESSAGES ];
static int s_nNextMessage;
static bool s_bLimitRepeats;	// set while in luasrc_pcall
static bool s_bSuppress;		// the current error has been reported often enough

static void luasrc_resetrepeats (void) {
  memset(s_MessageCounts, 0, sizeof( s_MessageCounts ));
  s_nNextMessage = 0;
}

// how often the message has been seen, including this time
static int luasrc_countmessage (const char *message) {
  unsigned int hash = 2166136261u;
  for (const char *p = message; *p; p++)
    hash = (hash ^ (unsigned char)*p) * 16777619u;
  for (int i = 0; i < LUA_MAX_MESSAGES; i++) {
    if (s_MessageCounts[i] && s_MessageHashes[i] == hash)
      return ++s_MessageCounts[i];
  }
  int i = s_nNextMessage;
  s_nNextMessage = (s_nNextMessage + 1) % LUA_MAX_MESSAGES;
  s_MessageHashes[i] = hash;
  s_MessageCounts[i] = 1;
  return 1;
}

// scripts and hook.lua report through dbg.Warning, record those too
void luasrc_logwarning (lua_State *L, const char *message) {
  int count = luasrc_countmessage(message);
  if (count <= LUA_MAX_REPEATS)
    luasrc_log(L, "warning: %s%s", message, count == LUA_MAX_REPEATS ? " (further repeats are not logged)" : "");
}

// Message handler for protected calls: records the error with a traceback and
// hands the error object on unchanged.
static int luasrc_traceback (lua_State *L) {
  char text[4096];
  const char *message = lua_tostring(L, 1);
  Q_snprintf(text, sizeof( text ), "error: %s", message ? message : "(error object is not a string)");
  int count = s_bLimitRepeats ? luasrc_countmessage(text) : 1;
  s_bSuppress = count > LUA_MAX_REPEATS;
  if (s_bSuppress) {
    lua_settop(L, 1);
    return 1;
  }
  if (count == LUA_MAX_REPEATS)
    Q_strncat(text, " (further repeats are not logged)", sizeof( text ), COPY_ALL_CHARACTERS);
  lua_Debug ar;
  for (int level = 1; level < 24 && lua_getstack(L, level, &ar); level++) {
    lua_getinfo(L, "Snl", &ar);
    char line[512];
    Q_snprintf(line, sizeof( line ), "\n\t%s:%d: in %s %s", ar.short_src, ar.currentline,
               ar.namewhat[0] ? ar.namewhat : ar.what, ar.name ? ar.name : "?");
    Q_strncat(text, line, sizeof( text ), COPY_ALL_CHARACTERS);
  }
  luasrc_log(L, "%s", text);
  lua_settop(L, 1);
  return 1;
}

// lua_pcall with luasrc_traceback as the message handler. Errors that do not
// reach the handler (syntax, memory) are recorded by luasrc_reporterror.
static int luasrc_docall (lua_State *L, int nargs, int nresults) {
  int base = lua_gettop(L) - nargs;
  lua_pushcfunction(L, luasrc_traceback);
  lua_insert(L, base);
  int status = lua_pcall(L, nargs, nresults, base);
  lua_remove(L, base);
  return status;
}

static void luasrc_reporterror (lua_State *L, int status) {
  const char *message = lua_isstring(L, -1) ? lua_tostring(L, -1) : "(error object is not a string)";
  Warning( "%s\n", message );
  if (status != LUA_ERRRUN)
    luasrc_log(L, "error: %s", message);
  lua_pop(L, 1);
}

static int luasrc_panic (lua_State *L) {
  luasrc_log(L, "PANIC, unprotected error: %s", lua_isstring(L, -1) ? lua_tostring(L, -1) : "?");
  return 0;
}

// require, wrapped to record which modules get run. A module that fails leaves
// no "ok" line, its error is recorded by whoever called require.
static int luasrc_require (lua_State *L) {
  const char *name = luaL_checkstring(L, 1);
  lua_settop(L, 1);
  lua_getfield(L, LUA_REGISTRYINDEX, "_LOADED");
  lua_getfield(L, -1, name);
  bool loaded = lua_toboolean(L, -1) != 0;
  lua_pop(L, 2);
  if (!loaded)
    luasrc_log(L, "require %s", name);
  lua_pushvalue(L, lua_upvalueindex(1));
  lua_pushvalue(L, 1);
  lua_call(L, 1, 1);
  if (!loaded)
    luasrc_log(L, "require %s: ok", name);
  return 1;
}

static void luasrc_hookstate (lua_State *L) {
  lua_atpanic(L, luasrc_panic);
  lua_getglobal(L, "require");
  lua_pushcclosure(L, luasrc_require, 1);
  lua_setglobal(L, "require");
}

#ifdef CLIENT_DLL
// A server can supply the Lua a client runs, so the client states get no os or
// io library, no way to load native code or bytecode, and can only read scripts
// below lua/ and gamemodes/ in the game directory.
static void luasrc_openlibs_client (lua_State *L) {
  static const luaL_Reg libs[] = {
    {"", luaopen_base},
    {LUA_LOADLIBNAME, luaopen_package},
    {LUA_TABLIBNAME, luaopen_table},
    {LUA_STRLIBNAME, luaopen_string},
    {LUA_MATHLIBNAME, luaopen_math},
    {LUA_DBLIBNAME, luaopen_debug},
    {NULL, NULL}
  };

  for (const luaL_Reg *lib = libs; lib->func; lib++) {
    lua_pushcfunction(L, lib->func);
    lua_pushstring(L, lib->name);
    lua_call(L, 1, 0);
  }

  lua_getglobal(L, LUA_LOADLIBNAME);
  lua_pushnil(L);
  lua_setfield(L, -2, "loadlib");
  lua_pushstring(L, "");
  lua_setfield(L, -2, "cpath");
  // package.loaders is { preload, Lua, C, all-in-one C }. Drop the two native ones.
  lua_getfield(L, -1, "loaders");
  lua_pushnil(L);
  lua_rawseti(L, -2, 4);
  lua_pushnil(L);
  lua_rawseti(L, -2, 3);
  lua_pop(L, 2);

  // The rest of the debug library can rewrite metatables, the registry and the
  // stacks of C functions, which defeats the type checks in the bindings.
  static const char *unsafeDebug[] = {
    "debug", "getfenv", "gethook", "getlocal", "getmetatable", "getregistry",
    "getupvalue", "setfenv", "sethook", "setlocal", "setmetatable", "setupvalue"
  };
  lua_getglobal(L, LUA_DBLIBNAME);
  for (int i = 0; i < (int)ARRAYSIZE( unsafeDebug ); i++) {
    lua_pushnil(L);
    lua_setfield(L, -2, unsafeDebug[i]);
  }
  lua_pop(L, 1);

  luasrc_SetSandboxRoot(engine->GetGameDirectory());
  lua_setfilefilter(L, luasrc_SandboxFilter);
}

// Removes from the table on top of the stack every function that neither has one
// of the prefixes nor is named.
static void luasrc_keeponly (lua_State *L, const char *const *prefixes, const char *const *names) {
  lua_pushnil(L);
  while (lua_next(L, -2) != 0) {
    if (lua_type(L, -2) == LUA_TSTRING && lua_isfunction(L, -1)) {
      const char *name = lua_tostring(L, -2);
      bool bKeep = name[0] == '_' && name[1] == '_';
      for (const char *const *p = prefixes; !bKeep && *p; p++)
        bKeep = Q_strncmp(name, *p, Q_strlen(*p)) == 0;
      for (const char *const *n = names; !bKeep && *n; n++)
        bKeep = Q_strcmp(name, *n) == 0;
      if (!bKeep) {
        lua_pushvalue(L, -2);
        lua_pushnil(L);
        lua_rawset(L, -5);  /* assigning nil is allowed during a traversal */
      }
    }
    lua_pop(L, 1);
  }
}

// The entity bindings reach deep into the engine and a server can supply the
// client script that calls them, so client states get the reading half only,
// plus sounds. A function is missing until someone has checked it is safe.
static void luasrc_restrictentities (lua_State *L) {
  static const char *prefixes[] = { "Get", "Is", "Has", "Eye", "World", "Local", NULL };
  static const char *entityNames[] = { "entindex", "BlocksLOS", "BloodColor", "BoundingRadius", "DidHit",
    "DidHitWorld", "DidHitNonWorldEntity", "EmitSound", "EmitAmbientSound", "StopSound", "PrecacheSound",
    "PrecacheScriptSound", "InSameTeam", "ShouldCollide", "CalcView", "Weapon_ShootPosition",
    "SetFlexWeight", "SetEyeTarget", "ClearFlex", NULL };
  static const char *metatables[] = { "CBaseEntity", "CBasePlayer", "CHL2MP_Player", "CBaseCombatWeapon", "CGameTrace" };
  for (int i = 0; i < (int)ARRAYSIZE( metatables ); i++) {
    lua_getfield(L, LUA_REGISTRYINDEX, metatables[i]);
    if (lua_istable(L, -1))
      luasrc_keeponly(L, prefixes, entityNames);
    lua_pop(L, 1);
  }

  static const char *utilPrefixes[] = { "Trace", "SharedRandom", NULL };
  static const char *utilNames[] = { "VecToYaw", "VecToPitch", "YawToVector", "PointContents", "IsLowViolence",
    "ShouldShowBlood", "IsSpaceEmpty", "PlayerByIndex", "EntityHasMatchingRootParent",
    "ScreenWidth", "ScreenHeight", "ComputeStringWidth", NULL };
  lua_getglobal(L, "UTIL");
  luasrc_keeponly(L, utilPrefixes, utilNames);
  lua_pop(L, 1);
}

// Scripts reach metatables through _R. Give client states a copy of those
// instead of the registry, so the entries the bindings type check against
// cannot be swapped. Call after all the libraries are open.
static void luasrc_copyregistry (lua_State *L) {
  lua_newtable(L);
  lua_pushnil(L);
  while (lua_next(L, LUA_REGISTRYINDEX) != 0) {
    if (lua_type(L, -2) == LUA_TSTRING && lua_tostring(L, -2)[0] != '_' && lua_istable(L, -1)) {
      lua_pushvalue(L, -2);
      lua_pushvalue(L, -2);
      lua_rawset(L, -5);
    }
    lua_pop(L, 1);
  }
  lua_setglobal(L, "_R");
}
#endif // CLIENT_DLL

static void tag_error (lua_State *L, int narg, int tag) {
  luaL_typerror(L, narg, lua_typename(L, tag));
}


LUALIB_API int luaL_checkboolean (lua_State *L, int narg) {
  int d = lua_toboolean(L, narg);
  if (d == 0 && !lua_isboolean(L, narg))  /* avoid extra test when d is not 0 */
    tag_error(L, narg, LUA_TBOOLEAN);
  return d;
}


LUALIB_API int luaL_optboolean (lua_State *L, int narg,
                                              int def) {
  return luaL_opt(L, luaL_checkboolean, narg, def);
}


#ifdef CLIENT_DLL
lua_State *LGameUI;
#endif

lua_State *L;

// Lua system
bool g_bLuaInitialized;

static int luasrc_print (lua_State *L) {
  int n = lua_gettop(L);  /* number of arguments */
  int i;
  char logged[4096];  /* the whole line, for lua_debug.log */
  logged[0] = '\0';
  lua_getglobal(L, "tostring");
  for (i=1; i<=n; i++) {
    const char *s;
    lua_pushvalue(L, -1);  /* function to be called */
    lua_pushvalue(L, i);   /* value to print */
    lua_call(L, 1, 1);
    s = lua_tostring(L, -1);  /* get result */
    if (s == NULL)
      return luaL_error(L, LUA_QL("tostring") " must return a string to "
                           LUA_QL("print"));
    if (i>1) {
      Msg("\t");
      Q_strncat(logged, "\t", sizeof( logged ), COPY_ALL_CHARACTERS);
    }
    Msg("%s", s);
    Q_strncat(logged, s, sizeof( logged ), COPY_ALL_CHARACTERS);
    lua_pop(L, 1);  /* pop result */
  }
  Msg("\n");
  luasrc_log(L, "print: %s", logged);
  return 0;
}


static int luasrc_type (lua_State *L) {
  luaL_checkany(L, 1);
  if (lua_getmetatable(L, 1)) {
    lua_pushstring(L, "__type");
	lua_rawget(L, -2);
	lua_remove(L, -2);
	if (!lua_isstring(L, -1))
	  lua_pop(L, 1);
	else
	  return 1;
  }
  lua_pushstring(L, luaL_typename(L, 1));
  return 1;
}


static int luasrc_include (lua_State *L) {
  lua_Debug ar1;
  if (!lua_getstack(L, 1, &ar1))
    return luaL_error(L, "include must be called from a script");
  lua_getinfo(L, "f", &ar1);
  lua_Debug ar2;
  lua_getinfo(L, ">S", &ar2);
  int iLength = Q_strlen( ar2.source );
  char source[MAX_PATH];
  Q_StrRight( ar2.source, iLength-1, source, sizeof( source ) );
  Q_StripFilename( source );
  char filename[MAX_PATH];
  Q_snprintf( filename, sizeof( filename ), "%s\\%s", source, luaL_checkstring(L, 1) );
  luasrc_dofile(L, filename);
  return 0;
}


static const luaL_Reg base_funcs[] = {
  {"print", luasrc_print},
  {"type", luasrc_type},
  {"include", luasrc_include},
  {NULL, NULL}
};


static void base_open (lua_State *L) {
#ifndef CLIENT_DLL
  /* set global _R */
  lua_pushvalue(L, LUA_REGISTRYINDEX);
  lua_setglobal(L, "_R");
#endif
  /* open lib into global table */
  luaL_register(L, "_G", base_funcs);
  lua_pop(L, 1);
  /* set global _E */
  lua_newtable(L);
  lua_setglobal(L, "_E");
#ifdef CLIENT_DLL
  lua_pushboolean(L, 1);
  lua_setglobal(L, "_CLIENT");  /* set global _CLIENT */
#else
  lua_pushboolean(L, 1);
  lua_setglobal(L, "_GAME");  /* set global _GAME */
#endif
}


void luasrc_setmodulepaths(lua_State *L) {
  lua_getglobal(L, LUA_LOADLIBNAME);
#ifdef CLIENT_DLL
	const char *gamePath = engine->GetGameDirectory();
#else
	char gamePath[ 256 ];
	engine->GetGameDir( gamePath, 256 );
#endif

#ifndef CLIENT_DLL
  //Andrew; set package.cpath.
  lua_getfield(L, -1, "cpath");
  //MAX_PATH + package.cpath:len();
  char lookupCPath[MAX_PATH+99];
  Q_snprintf( lookupCPath, sizeof( lookupCPath ), "%s\\%s;%s", gamePath,
#ifdef _WIN32
    LUA_PATH_MODULES "\\?.dll",
#elif _LINUX
    LUA_PATH_MODULES "\\?.so",
#endif
	luaL_checkstring(L, -1) );
#ifdef _WIN32  // elsewhere case matters, also in the folders above the game
  Q_strlower( lookupCPath );
#endif
  Q_FixSlashes( lookupCPath );
  lua_pop(L, 1);  /* pop result */
  lua_pushstring(L, lookupCPath);
  lua_setfield(L, -2, "cpath");

#endif // !CLIENT_DLL

#ifdef CLIENT_DLL
  lua_pushstring(L, "");
  lua_setfield(L, -2, "path");
#endif // CLIENT_DLL

  //Andrew; set package.path.
  lua_getfield(L, -1, "path");
  //MAX_PATH + package.path:len();
  char lookupPath[MAX_PATH+197];
  Q_snprintf( lookupPath, sizeof( lookupPath ), "%s\\%s;%s", gamePath, LUA_PATH_MODULES "\\?.lua", luaL_checkstring(L, -1) );
#ifdef _WIN32  // elsewhere case matters, also in the folders above the game
  Q_strlower( lookupPath );
#endif
  Q_FixSlashes( lookupPath );
  lua_pop(L, 1);  /* pop result */
  lua_pushstring(L, lookupPath);
  lua_setfield(L, -2, "path");

  lua_pop(L, 1);  /* pop result */
}

#ifdef CLIENT_DLL
static int luasrc_nosave (lua_State *L_) {
  lua_pushboolean(L_, 0);
  return 1;
}

void luasrc_init_gameui (void) {
  LGameUI = luaL_newstate();
  s_pGameUIRegistry = lua_topointer(LGameUI, LUA_REGISTRYINDEX);
  luasrc_log(LGameUI, "state init (" LUA_RELEASE ")");

  luasrc_openlibs_client(LGameUI);
  base_open(LGameUI);
  luasrc_openbit(LGameUI);
  lua_pushboolean(LGameUI, 1);
  lua_setglobal(LGameUI, "_GAMEUI");  /* set global _GAMEUI */

  luasrc_setmodulepaths(LGameUI);

  // what the main menu scripts need, nothing that touches the game
  static const lua_CFunction gameui[] = {
    luaopen_Color, luaopen_ConCommand, luaopen_dbg, luaopen_engine, luaopen_enginevgui, luaopen_FCVAR,
    luaopen_KeyValues, luaopen_HFont, luaopen_HScheme, luaopen_IScheme, luaopen_scheme, luaopen_surface,
    luaopen_FONTFLAG, luaopen_input, luaopen_Panel, luaopen_EditablePanel, luaopen_vgui_Panel,
    luaopen_vgui_Frame, luaopen_vgui_Button, luaopen_vgui_CheckButton, luaopen_vgui_PropertyPage,
    luaopen_vgui_PropertyDialog
  };
  for (int i = 0; i < (int)ARRAYSIZE( gameui ); i++) {
    lua_pushcfunction(LGameUI, gameui[i]);
    lua_call(LGameUI, 0, 0);
  }
  // the content dialog saves the Steam games to mount. There is no mounting and
  // client scripts write no files, so saving only reports failure
  lua_getfield(LGameUI, LUA_REGISTRYINDEX, "KeyValues");
  lua_pushcfunction(LGameUI, luasrc_nosave);
  lua_setfield(LGameUI, -2, "SaveToFile");
  lua_pop(LGameUI, 1);

  luasrc_copyregistry(LGameUI);
  luasrc_hookstate(LGameUI);
}

void luasrc_shutdown_gameui (void) {
  luasrc_releasepanels(LGameUI);
  luasrc_log(LGameUI, "state shutdown");
  const void *pRegistry = lua_topointer(LGameUI, LUA_REGISTRYINDEX);
  lua_close(LGameUI);
  ResetKeyValuesDatabase(pRegistry);
  LGameUI = NULL;
  s_pGameUIRegistry = NULL;
}
#endif

void luasrc_init (void) {
  if (g_bLuaInitialized)
	  return;
  g_bLuaInitialized = true;

  luasrc_resetrepeats();
  L = lua_open();
  luasrc_log(L, "state init (" LUA_RELEASE ")");

#ifdef CLIENT_DLL
  luasrc_openlibs_client(L);
#else
  luaL_openlibs(L);
#endif
  base_open(L);
  luasrc_openbit(L);

  // Andrew; Someone set us up the path for great justice
  luasrc_setmodulepaths(L);

  luasrc_openlibs(L);
#ifdef CLIENT_DLL
  luasrc_keeppredicted(L);
  luasrc_restrictentities(L);
  luasrc_copyregistry(L);
#endif
#ifdef HL2SB
  // the optional module adds its functions to the libraries above
  SB_ExtrasLuaOpen(L);
#endif
  luasrc_hookstate(L);

  Msg( "Lua initialized (" LUA_VERSION ")\n" );
}

void luasrc_shutdown (void) {
  if (!g_bLuaInitialized)
	  return;

  g_bLuaInitialized = false;

  if ( contentSearchPath[0] )
  {
    filesystem->RemoveSearchPath( contentSearchPath, "MOD" );
    contentSearchPath[0] = '\0';
  }

#ifndef CLIENT_DLL
  ResetScriptedWeaponList();
#endif

  RemoveGlobalChangeCallbacks();

#ifdef HL2SB
  // before the state closes, which holds their callbacks
  SB_HttpCancelAll();
  SB_ExtrasLuaClose(L);
#endif

#ifdef CLIENT_DLL
  luasrc_releasepanels(L);
#endif
  luasrc_log(L, "state shutdown");
  const void *pRegistry = lua_topointer(L, LUA_REGISTRYINDEX);
  lua_close(L);
  L = NULL;
  ResetKeyValuesDatabase(pRegistry);
}

LUA_API int luasrc_dostring (lua_State *L, const char *string) {
  int iError = luaL_loadstring(L, string);
  if (iError == 0)
    iError = luasrc_docall(L, 0, LUA_MULTRET);
  if (iError != 0)
    luasrc_reporterror(L, iError);
  return iError;
}

LUA_API int luasrc_dofile (lua_State *L, const char *filename) {
#ifndef _WIN32
  // scripts and the code above write Windows paths
  char fixed[ 1024 ];
  Q_strncpy( fixed, filename, sizeof( fixed ) );
  Q_FixSlashes( fixed );
  filename = fixed;
#endif
  luasrc_log(L, "run %s", filename);
  int iError = luaL_loadfile(L, filename);
  if (iError == 0)
    iError = luasrc_docall(L, 0, LUA_MULTRET);
  luasrc_log(L, "run %s: %s", filename, iError == 0 ? "ok" : "failed");
  if (iError != 0)
    luasrc_reporterror(L, iError);
  return iError;
}

LUA_API void luasrc_dofolder (lua_State *L, const char *path)
{
	FileFindHandle_t fh;

	char searchPath[ 512 ];
	Q_snprintf( searchPath, sizeof( searchPath ), "%s\\*.lua", path );

	char const *fn = g_pFullFileSystem->FindFirstEx( searchPath, "MOD", &fh );
	while ( fn )
	{
		if ( fn[0] != '.' )
		{
			char ext[ 10 ];
			Q_ExtractFileExtension( fn, ext, sizeof( ext ) );

			if ( !Q_stricmp( ext, "lua" ) )
			{
				char relative[ 512 ];
				char loadname[ 512 ];
				Q_snprintf( relative, sizeof( relative ), "%s\\%s", path, fn );
				filesystem->RelativePathToFullPath( relative, "MOD", loadname, sizeof( loadname ) );
				luasrc_dofile( L, loadname );
			}
		}

		fn = g_pFullFileSystem->FindNext( fh );
	}
	g_pFullFileSystem->FindClose( fh );
}

LUA_API int luasrc_pcall (lua_State *L, int nargs, int nresults, int errfunc) {
  bool bLimitRepeats = s_bLimitRepeats;
  s_bLimitRepeats = true;
  s_bSuppress = false;
  int iError = errfunc ? lua_pcall(L, nargs, nresults, errfunc) : luasrc_docall(L, nargs, nresults);
  s_bLimitRepeats = bLimitRepeats;
  if (iError != 0) {
    if (s_bSuppress)
      lua_pop(L, 1);
    else
      luasrc_reporterror(L, iError);
  }
  s_bSuppress = false;
  return iError;
}

bool luasrc_canhookpanel (lua_State *L_) {
  return L_ != NULL && ThreadInMainThread();
}

bool luasrc_beginpanelmethod (lua_State *L_, int ref, const char *name) {
  if (ref == LUA_NOREF || !lua_checkstack(L_, 32))
    return false;
  lua_rawgeti(L_, LUA_REGISTRYINDEX, ref);
  if (!lua_istable(L_, -1)) {
    lua_pop(L_, 1);
    return false;
  }
  lua_pushstring(L_, name);
  lua_rawget(L_, -2);
  lua_remove(L_, -2);
  if (!lua_isfunction(L_, -1)) {
    lua_pop(L_, 1);
    return false;
  }
  return true;
}

bool luasrc_canhook (void) {
  // some hooks can be reached from bone setup and other worker threads
  return g_bLuaInitialized && ThreadInMainThread();
}

// globals are read raw, so no script code runs outside a protected call
static void luasrc_getglobalraw (lua_State *L, const char *name) {
  lua_pushstring(L, name);
  lua_rawget(L, LUA_GLOBALSINDEX);
}

void luasrc_pushnils (lua_State *L, int n) {
  for (int i = 0; i < n; i++)
    lua_pushnil(L);
}

bool luasrc_beginhook (lua_State *L, const char *name) {
  if (!lua_checkstack(L, 32))
    return false;
  luasrc_getglobalraw(L, "hook");
  if (!lua_istable(L, -1)) {
    lua_pop(L, 1);
    return false;
  }
  lua_pushliteral(L, "call");
  lua_rawget(L, -2);
  if (!lua_isfunction(L, -1)) {
    lua_pop(L, 2);
    return false;
  }
  lua_remove(L, -2);
  lua_pushstring(L, name);
  luasrc_getglobalraw(L, "_GAMEMODE");
  return true;
}

void luasrc_endcall (lua_State *L, int nargs, int nresults) {
  if (luasrc_pcall(L, nargs, nresults, 0) != 0)
    luasrc_pushnils(L, nresults);
}

bool luasrc_isudata (lua_State *L, int idx, const char *tname) {
  if (lua_type(L, idx) != LUA_TUSERDATA || !lua_getmetatable(L, idx))
    return false;
  lua_getfield(L, LUA_REGISTRYINDEX, tname);
  bool bSame = lua_rawequal(L, -1, -2) != 0;
  lua_pop(L, 2);
  return bSame;
}

const char *luasrc_tempstring (lua_State *L, int idx) {
  static char buffers[4][1024];
  static int next;
  next = (next + 1) % 4;
  const char *value = lua_tostring(L, idx);
  Q_strncpy(buffers[next], value ? value : "", sizeof( buffers[next] ));
  return buffers[next];
}

bool luasrc_gamemodehas (const char *name) {
  if (!luasrc_canhook() || !lua_checkstack(L, 4))
    return false;
  int top = lua_gettop(L);
  bool bFound = false;
  luasrc_getglobalraw(L, "_GAMEMODE");
  if (lua_istable(L, -1)) {
    lua_pushstring(L, name);
    lua_rawget(L, -2);
    bFound = lua_isfunction(L, -1);
  }
  lua_settop(L, top);
  return bFound;
}

LUA_API void luasrc_print(lua_State *L, int narg) {
  lua_getglobal(L, "tostring");
  const char *s;
  lua_pushvalue(L, -1);  /* function to be called */
  lua_pushvalue(L, narg);   /* value to print */
  lua_call(L, 1, 1);
  s = lua_tostring(L, -1);  /* get result */
  Msg( " %d:\t%s\n", narg, s );
  lua_pop(L, 1);  /* pop result */
  lua_pop(L, 1);  /* pop function */
}

LUA_API void luasrc_dumpstack(lua_State *L) {
  int n = lua_gettop(L);  /* number of objects */
  int i;
  lua_getglobal(L, "tostring");
  for (i=1; i<=n; i++) {
	const char *s;
	lua_pushvalue(L, -1);  /* function to be called */
	lua_pushvalue(L, i);   /* value to print */
	lua_call(L, 1, 1);
	s = lua_tostring(L, -1);  /* get result */
	Msg( " %d:\t%s\n", i, s );
	lua_pop(L, 1);  /* pop result */
  }
  lua_pop(L, 1);  /* pop function */
}

// Calls <lib>.register( <table>, classname ) with the global the script filled in.
static bool luasrc_register (const char *lib, const char *table, const char *className) {
  int top = lua_gettop(L);
  bool bRegistered = false;
  lua_getglobal(L, lib);
  if (lua_istable(L, -1)) {
    lua_getfield(L, -1, "register");
    lua_getglobal(L, table);
    if (lua_isfunction(L, -2) && lua_istable(L, -1)) {
      lua_pushstring(L, className);
      bRegistered = luasrc_pcall(L, 2, 0, 0) == 0;
    }
  }
  lua_settop(L, top);
  return bRegistered;
}

// Runs <path>lua/<kind>/<name>/init.lua (cl_init.lua on the client) for every
// folder found, with the table the script fills in as a global.
static void luasrc_loadscripted (const char *path, const char *folder, const char *kind, const char *table,
                                 const char *lib, const char *base, const char *factory) {
  char root[ MAX_PATH ];
  Q_snprintf( root, sizeof( root ), "%s" LUA_ROOT "\\%s\\*", path, folder );

  FileFindHandle_t fh;
  for ( const char *fn = g_pFullFileSystem->FindFirstEx( root, "MOD", &fh ); fn; fn = g_pFullFileSystem->FindNext( fh ) )
  {
    if ( fn[0] == '.' || !g_pFullFileSystem->FindIsDirectory( fh ) )
      continue;

    char className[ MAX_WEAPON_STRING ];
    Q_strncpy( className, fn, sizeof( className ) );
    Q_strlower( className );

    char filename[ MAX_PATH ];
    char fullpath[ MAX_PATH ];
#ifdef CLIENT_DLL
    Q_snprintf( filename, sizeof( filename ), "%s" LUA_ROOT "\\%s\\%s\\cl_init.lua", path, folder, className );
#else
    Q_snprintf( filename, sizeof( filename ), "%s" LUA_ROOT "\\%s\\%s\\init.lua", path, folder, className );
#endif
    if ( !filesystem->FileExists( filename, "MOD" ) )
      continue;
    filesystem->RelativePathToFullPath( filename, "MOD", fullpath, sizeof( fullpath ) );

    lua_newtable( L );
    char scriptFolder[ MAX_PATH ];
    Q_snprintf( scriptFolder, sizeof( scriptFolder ), "%s\\%s", folder, className );
    lua_pushstring( L, scriptFolder );
    lua_setfield( L, -2, "__folder" );
    lua_pushstring( L, base );
    lua_setfield( L, -2, "__base" );
    if ( factory )
    {
      lua_pushstring( L, factory );
      lua_setfield( L, -2, "__factory" );
    }
    lua_setglobal( L, table );

    if ( luasrc_dofile( L, fullpath ) == 0 && luasrc_register( lib, table, className ) )
    {
#ifndef CLIENT_DLL
      // the client gets its classes with the entities the server sends
      if ( !factory )
        RegisterScriptedWeapon( className );
      else
      {
        lua_getglobal( L, table );
        lua_getfield( L, -1, "__factory" );
        const char *pszFactory = lua_tostring( L, -1 );
        if ( pszFactory && !Q_strcmp( pszFactory, "CBaseAnimating" ) )
          RegisterScriptedEntity( className );
        else if ( pszFactory && !Q_strcmp( pszFactory, "CBaseTrigger" ) )
          RegisterScriptedTrigger( className );
        lua_pop( L, 2 );
      }
#endif
    }
    lua_pushnil( L );
    lua_setglobal( L, table );
  }
  g_pFullFileSystem->FindClose( fh );
}

void luasrc_LoadEntities (const char *path)
{
  luasrc_loadscripted( path ? path : "", "entities", "entity", "ENT", "entity",
                       LUA_BASE_ENTITY_CLASS, LUA_BASE_ENTITY_FACTORY );
}

void luasrc_LoadWeapons (const char *path)
{
  luasrc_loadscripted( path ? path : "", "weapons", "weapon", "SWEP", "weapon", LUA_BASE_WEAPON, NULL );
}

// gamemode names become part of file paths, and a client takes the value of the
// gamemode cvar from the server
static bool luasrc_validgamemodename (const char *name) {
  if (!name[0] || Q_strlen(name) > 64)
    return false;
  for (const char *p = name; *p; p++) {
    if (!V_isalnum(*p) && *p != '_' && *p != '-')
      return false;
  }
  return true;
}

bool luasrc_LoadGamemode (const char *gamemode) {
  if (!luasrc_validgamemodename(gamemode)) {
    Warning( "ERROR: Invalid gamemode name!\n" );
    return false;
  }
  char gamemodepath[MAX_PATH];
  Q_snprintf( gamemodepath, sizeof( gamemodepath ), "gamemodes\\%s", gamemode );
  char filename[MAX_PATH];
  char fullpath[MAX_PATH];
#ifdef CLIENT_DLL
  Q_snprintf( filename, sizeof( filename ), "%s\\gamemode\\cl_init.lua", gamemodepath );
#else
  Q_snprintf( filename, sizeof( filename ), "%s\\gamemode\\init.lua", gamemodepath );
#endif
  if ( !filesystem->FileExists( filename, "MOD" ) )
  {
    Warning( "ERROR: Attempted to load an invalid gamemode!\n" );
    return false;
  }
  lua_newtable(L);
  lua_pushstring(L, gamemodepath);
  lua_setfield(L, -2, "__folder");
  lua_setglobal(L, "GM");
  filesystem->RelativePathToFullPath( filename, "MOD", fullpath, sizeof( fullpath ) );
  bool bLoaded = false;
  if (luasrc_dofile(L, fullpath) == 0) {
    int top = lua_gettop(L);
    lua_getglobal(L, "gamemode");
    if (lua_istable(L, -1)) {
      lua_getfield(L, -1, "register");
      lua_getglobal(L, "GM");
      if (lua_isfunction(L, -2) && lua_istable(L, -1)) {
        lua_pushstring(L, gamemode);
        lua_getfield(L, -2, "__base");
        if (lua_isnoneornil(L, -1) && Q_strcmp(gamemode, LUA_BASE_GAMEMODE) != 0) {
          lua_pop(L, 1);
          lua_pushstring(L, LUA_BASE_GAMEMODE);
        }
        bLoaded = luasrc_pcall(L, 3, 0, 0) == 0;
      }
    }
    lua_settop(L, top);
  }
  else
    Warning( "ERROR: Attempted to load an invalid gamemode!\n" );
  lua_pushnil(L);
  lua_setglobal(L, "GM");
  return bLoaded;
}

bool luasrc_SetGamemode (const char *gamemode) {
  if (!luasrc_validgamemodename(gamemode))
    return false;
  int top = lua_gettop(L);
  lua_getglobal(L, "gamemode");
  if (lua_istable(L, -1))
    lua_getfield(L, -1, "get");
  if (!lua_isfunction(L, -1)) {
    lua_settop(L, top);
    Warning( "ERROR: Failed to load gamemode module!\n" );
    return false;
  }
  lua_pushstring(L, gamemode);
  if (luasrc_pcall(L, 1, 1, 0) != 0 || !lua_istable(L, -1)) {
    lua_settop(L, top);
    Warning( "ERROR: Failed to set gamemode!\n" );
    return false;
  }
  lua_setglobal(L, "_GAMEMODE");
  lua_settop(L, top);

#ifdef CLIENT_DLL
  const char *gamePath = engine->GetGameDirectory();
#else
  char gamePath[MAX_PATH];
  engine->GetGameDir( gamePath, sizeof( gamePath ) );
#endif
  // the filesystem would take a relative path from the working directory
  Q_snprintf( contentSearchPath, sizeof( contentSearchPath ), "%s\\gamemodes\\%s\\content", gamePath, gamemode );
  filesystem->AddSearchPath( contentSearchPath, "MOD" );
  char loadPath[MAX_PATH];
  Q_snprintf( loadPath, sizeof( loadPath ), "gamemodes\\%s\\content\\", gamemode );
  luasrc_LoadWeapons( loadPath );
  luasrc_LoadEntities( loadPath );

  luasrc_log(L, "gamemode %s", gamemode);
  BEGIN_LUA_CALL_HOOK("Initialize");
  END_LUA_CALL_HOOK(0,0);
  return true;
}

void luasrc_loadgame (void) {
  luasrc_dofolder( L, LUA_PATH_EXTENSIONS );
  luasrc_dofolder( L, LUA_PATH_MODULES );
  luasrc_dofolder( L, LUA_PATH_GAME_SHARED );
#ifdef CLIENT_DLL
  luasrc_dofolder( L, LUA_PATH_GAME_CLIENT );
#else
  luasrc_dofolder( L, LUA_PATH_GAME_SERVER );
#endif
  luasrc_LoadWeapons();
  luasrc_LoadEntities();

  // the base gamemode first, the others inherit from it
  luasrc_LoadGamemode( LUA_BASE_GAMEMODE );
  const char *name = gamemode.GetString();
  if (Q_stricmp( name, LUA_BASE_GAMEMODE ) && !luasrc_LoadGamemode( name ))
  {
#ifdef CLIENT_DLL
    Warning( "You do not have the server's gamemode \"%s\": there is no download, "
             "copy gamemodes and lua from the player who hosts.\n", name );
#endif
    name = LUA_BASE_GAMEMODE;
  }
  luasrc_SetGamemode( name );
}

#ifdef LUA_SDK
#ifdef CLIENT_DLL
	CON_COMMAND( lua_dostring_cl, "Run a Lua string" )
	{
		if ( !g_bLuaInitialized )
			return;

		if ( args.ArgC() == 1 )
		{
			Msg( "Usage: lua_dostring_cl <string>\n" );
			return;
		}

		int status = luasrc_dostring( L, args.ArgS() );
		if (status == 0 && lua_gettop(L) > 0) {  /* any result to print? */
		  lua_getglobal(L, "print");
		  lua_insert(L, 1);
		  if (lua_pcall(L, lua_gettop(L)-1, 0, 0) != 0)
			Warning("%s", lua_pushfstring(L,
							  "error calling " LUA_QL("print") " (%s)",
							  lua_tostring(L, -1)));
		}
		lua_settop(L, 0);  /* clear stack */
	}
#else
	CON_COMMAND( lua_dostring, "Run a Lua string" )
	{
		if ( !g_bLuaInitialized )
			return;

		if ( !UTIL_IsCommandIssuedByServerAdmin() )
			return;

		if ( args.ArgC() == 1 )
		{
			Msg( "Usage: lua_dostring <string>\n" );
			return;
		}

		int status = luasrc_dostring( L, args.ArgS() );
		if (status == 0 && lua_gettop(L) > 0) {  /* any result to print? */
		  lua_getglobal(L, "print");
		  lua_insert(L, 1);
		  if (lua_pcall(L, lua_gettop(L)-1, 0, 0) != 0)
			Warning("%s", lua_pushfstring(L,
							  "error calling " LUA_QL("print") " (%s)",
							  lua_tostring(L, -1)));
		}
		lua_settop(L, 0);  /* clear stack */
	}
#endif

static int DoFileCompletion( const char *partial, char commands[ COMMAND_COMPLETION_MAXITEMS ][ COMMAND_COMPLETION_ITEM_LENGTH ] )
{
	int current = 0;

#ifdef CLIENT_DLL
	const char *cmdname = "lua_dofile_cl";
#else
	const char *cmdname = "lua_dofile";
#endif
	char *substring = NULL;
	int substringLen = 0;
	if ( Q_strstr( partial, cmdname ) && strlen(partial) > strlen(cmdname) + 1 )
	{
		substring = (char *)partial + strlen( cmdname ) + 1;
		substringLen = strlen(substring);
	}
	
	FileFindHandle_t fh;

	char WildCard[ MAX_PATH ] = { 0 };
	if ( substring == NULL )
		substring = "";
	Q_snprintf( WildCard, sizeof( WildCard ), LUA_ROOT "\\%s*", substring );
	Q_FixSlashes( WildCard );
	char const *fn = g_pFullFileSystem->FindFirstEx( WildCard, "MOD", &fh );
	while ( fn && current < COMMAND_COMPLETION_MAXITEMS )
	{
		if ( fn[0] != '.' )
		{
			char filename[ MAX_PATH ] = { 0 };
			Q_snprintf( filename, sizeof( filename ), LUA_ROOT "\\%s\\%s", substring, fn );
			Q_FixSlashes( filename );
			if ( filesystem->FileExists( filename, "MOD" ) )
			{
				Q_snprintf( commands[ current ], sizeof( commands[ current ] ), "%s %s%s", cmdname, substring, fn );
				current++;
			}
		}

		fn = g_pFullFileSystem->FindNext( fh );
	}
	g_pFullFileSystem->FindClose( fh );

	return current;
}

#ifdef CLIENT_DLL
	CON_COMMAND_F_COMPLETION( lua_dofile_cl, "Load and run a Lua file", 0, DoFileCompletion )
	{
		if ( !g_bLuaInitialized )
			return;

		if ( args.ArgC() == 1 )
		{
			Msg( "Usage: lua_dofile_cl <filename>\n" );
			return;
		}

		char fullpath[ 512 ] = { 0 };
		char filename[ 256 ] = { 0 };
		Q_snprintf( filename, sizeof( filename ), LUA_ROOT "\\%s", args.ArgS() );
		Q_strlower( filename );
		Q_FixSlashes( filename );
		if ( filesystem->FileExists( filename, "MOD" ) )
		{
			filesystem->RelativePathToFullPath( filename, "MOD", fullpath, sizeof( fullpath ) );
		}
		else
		{
			Q_snprintf( fullpath, sizeof( fullpath ), "%s\\" LUA_ROOT "\\%s", engine->GetGameDirectory(), args.ArgS() );
			Q_strlower( fullpath );
			Q_FixSlashes( fullpath );
		}

		if ( Q_strstr( fullpath, ".." ) )
		{
			return;
		}
		Msg( "Running file %s...\n", args.ArgS() );
		luasrc_dofile( L, fullpath );
	}
#else
	CON_COMMAND_F_COMPLETION( lua_dofile, "Load and run a Lua file", 0, DoFileCompletion )
	{
		if ( !g_bLuaInitialized )
			return;

		if ( !UTIL_IsCommandIssuedByServerAdmin() )
			return;

		if ( args.ArgC() == 1 )
		{
			Msg( "Usage: lua_dofile <filename>\n" );
			return;
		}

		char fullpath[ 512 ] = { 0 };
		char filename[ 256 ] = { 0 };
		Q_snprintf( filename, sizeof( filename ), LUA_ROOT "\\%s", args.ArgS() );
		Q_strlower( filename );
		Q_FixSlashes( filename );
		if ( filesystem->FileExists( filename, "MOD" ) )
		{
			filesystem->RelativePathToFullPath( filename, "MOD", fullpath, sizeof( fullpath ) );
		}
		else
		{
			// filename is local to game dir for Steam, so we need to prepend game dir for regular file load
			char gamePath[256];
			engine->GetGameDir( gamePath, 256 );
			Q_StripTrailingSlash( gamePath );
			Q_snprintf( fullpath, sizeof( fullpath ), "%s\\" LUA_ROOT "\\%s", gamePath, args.ArgS() );
			Q_strlower( fullpath );
			Q_FixSlashes( fullpath );
		}

		if ( Q_strstr( fullpath, ".." ) )
		{
			return;
		}
		Msg( "Running file %s...\n", args.ArgS() );
		luasrc_dofile( L, fullpath );
	}
#endif

#if DEBUG
#ifdef CLIENT_DLL
	CON_COMMAND( lua_dumpstack_cl, "Prints the Lua stack" )
	{
	  if (!g_bLuaInitialized)
	    return;
	  int n = lua_gettop(L);  /* number of objects */
	  int i;
	  lua_getglobal(L, "tostring");
	  for (i=1; i<=n; i++) {
		const char *s;
		lua_pushvalue(L, -1);  /* function to be called */
		lua_pushvalue(L, i);   /* value to print */
		lua_call(L, 1, 1);
		s = lua_tostring(L, -1);  /* get result */
		Warning( " %d:\t%s\n", i, s );
		lua_pop(L, 1);  /* pop result */
	  }
	  lua_pop(L, 1);  /* pop function */
	  if (n>0)
	    Warning( "Warning: %d object(s) left on the stack!\n", n );
	}
#else
	CON_COMMAND( lua_dumpstack, "Prints the Lua stack" )
	{
	  if (!g_bLuaInitialized)
	    return;
	  int n = lua_gettop(L);  /* number of objects */
	  int i;
	  lua_getglobal(L, "tostring");
	  for (i=1; i<=n; i++) {
		const char *s;
		lua_pushvalue(L, -1);  /* function to be called */
		lua_pushvalue(L, i);   /* value to print */
		lua_call(L, 1, 1);
		s = lua_tostring(L, -1);  /* get result */
		Warning( " %d:\t%s\n", i, s );
		lua_pop(L, 1);  /* pop result */
	  }
	  lua_pop(L, 1);  /* pop function */
	  if (n>0)
	    Warning( "Warning: %d object(s) left on the stack!\n", n );
	}
#endif
#endif
#endif
