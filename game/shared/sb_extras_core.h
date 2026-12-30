//===========================================================================//
//
// Purpose: the game's side of the sb_extras module, see sb_extras.h. All of
//          these do nothing when the module is absent.
//
//===========================================================================//

#ifndef SB_EXTRAS_CORE_H
#define SB_EXTRAS_CORE_H

#ifdef _WIN32
#pragma once
#endif

#include "sb_extras.h"

// from luamanager
void SB_ExtrasLuaOpen( lua_State *L );
void SB_ExtrasLuaClose( lua_State *L );

#ifdef CLIENT_DLL
bool SB_ExtrasWantsData( unsigned int size );
void SB_ExtrasData( const void *data, unsigned int size );

// sb_audio.cpp
bool SB_AudioServerAllowed();
int SB_AudioPlayBytes( const void *data, unsigned int size, const SBSoundParams *params, int *id, const char **error );
void SB_AudioPushChannel( lua_State *L, int id );
bool SB_AudioWindow( lua_State *L, int idx, SBSoundWindow *window );
#else
void SB_ExtrasAudioStop( int soundId, const int *players, int count );

// sb_audio_server.cpp
int SB_AudioCheckPlayers( lua_State *L, int idx, int *players, int most );
int SB_AudioNextId();

// sb_sandbox.cpp
unsigned long SB_AnimatedCheck( lua_State *L, int idx );
int SB_AnimatedLayerCount();
int SB_AnimatedSequenceCount( unsigned long ent );
bool SB_AnimatedLayerInfo( unsigned long ent, int layer, SBLayer *info );
void SB_AnimatedLayerPlayOnce( unsigned long ent, int layer, int sequence );
void SB_AnimatedLayerWeight( unsigned long ent, int layer, float weight );
#endif

#endif // SB_EXTRAS_CORE_H
