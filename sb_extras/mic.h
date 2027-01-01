//===========================================================================//
//
// Purpose: the microphone, 16 kHz mono 16 bit, through WinMM (elsewhere SDL). Nothing here
//          touches the game or Lua.
//
//===========================================================================//

#ifndef SB_MIC_H
#define SB_MIC_H

#ifdef _WIN32
#pragma once
#endif

#include <string>

#define SB_MIC_MAX_SECONDS	60

bool Mic_Available();
const char *Mic_Start();		// NULL, or why not
void Mic_Frame();				// keeps what has arrived
bool Mic_Recording();
// ends the recording: a WAV file, or false when nothing was recorded
bool Mic_Stop( std::string &wav );

#endif // SB_MIC_H
