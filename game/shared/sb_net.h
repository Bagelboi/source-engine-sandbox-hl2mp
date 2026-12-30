//===========================================================================//
//
// Purpose: messages between client and server (sbnet), see sb_net.cpp
//
//===========================================================================//

#ifndef SB_NET_H
#define SB_NET_H

#ifdef _WIN32
#pragma once
#endif

struct lua_State;

LUALIB_API int luaopen_sbnet( lua_State *L );

#ifndef CLIENT_DLL
// from the game DLL's player hooks
void SB_NetPlayerActive( int player );
void SB_NetPlayerGone( int player );
// a client's "sbnet" KeyValues command; player is the engine's sender
void SB_NetClientData( int player, const char *pData );

//-----------------------------------------------------------------------------
// Bytes to a client for the sb_extras module. They travel like a message but
// are of a kind of their own: no script can send or receive them.
//-----------------------------------------------------------------------------
int SB_NetBlobCreate( const void *data, unsigned int size );
bool SB_NetBlobQueue( int blob, int player );
bool SB_NetBlobPending( int blob );			// still waiting to be sent to someone
void SB_NetBlobCancel( int blob, int player );
void SB_NetBlobRelease( int blob );
#endif

#endif // SB_NET_H
