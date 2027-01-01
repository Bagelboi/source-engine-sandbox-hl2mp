//===========================================================================//
//
// Purpose: text to PCM with Windows speech (SAPI), elsewhere with eSpeak NG
//          if it is installed, on a thread of its own.
//          Nothing here touches the game or Lua.
//
//===========================================================================//

#ifndef SB_SPEECH_H
#define SB_SPEECH_H

#ifdef _WIN32
#pragma once
#endif

#include <string>
#include <vector>

#define SB_SPEECH_RATE	22050		// mono, 16 bit

struct SpeechJob;

bool Speech_Available();
// NULL when no thread could be started. The text is spoken as plain text
SpeechJob *Speech_Start( const std::string &utf8, const std::string &voice, int rate );
bool Speech_Finished( SpeechJob *job );
// only when finished: false with a reason
bool Speech_Result( SpeechJob *job, std::vector< short > &samples, std::string &error );
void Speech_Free( SpeechJob *job );		// stops it and waits for the thread
void Speech_Voices( std::vector< std::string > &names );

#endif // SB_SPEECH_H
