//===========================================================================//
//
// Purpose: The Lua debug log, <game dir>/lua_debug.log.
//
//===========================================================================//

#ifndef LUALOG_H
#define LUALOG_H
#ifdef _WIN32
#pragma once
#endif

// The log lives in this directory. Nothing is written until it is set.
void lualog_SetDirectory( const char *pGameDir );

// Appends the text, one timestamped and tagged line for each line in it.
// Each call opens, writes and closes the file, so nothing is lost on a crash and
// the client and server DLLs can share it.
void lualog_Write( const char *pTag, const char *pText );

#endif // LUALOG_H
