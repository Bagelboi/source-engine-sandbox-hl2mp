//===========================================================================//
//
// Purpose: Which files a client Lua state may open.
//
//===========================================================================//

#ifndef LUASANDBOX_H
#define LUASANDBOX_H
#ifdef _WIN32
#pragma once
#endif

#include <stddef.h>

// The game directory, an absolute path. Nothing is accepted until this is set.
void luasrc_SetSandboxRoot( const char *pGameDir );

// lua_FileFilter: accepts only *.lua files below <game dir>/lua,
// <game dir>/gamemodes and <game dir>/addons/<name>/lua, and writes the normalised absolute path to resolved.
// Relative names are taken to be relative to the game directory.
int luasrc_SandboxFilter( const char *filename, char *resolved, size_t size );

#endif // LUASANDBOX_H
