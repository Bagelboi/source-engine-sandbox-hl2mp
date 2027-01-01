//===========================================================================//
//
// Purpose: HTTP for scripts, over WinHTTP (elsewhere libcurl) on worker threads. Requests reach
//          public addresses only. Finished requests are handed back on the main
//          thread, once a frame.
//
//===========================================================================//

#ifndef SB_HTTP_H
#define SB_HTTP_H

#ifdef _WIN32
#pragma once
#endif

#include <string>
#include <utility>
#include <vector>

struct lua_State;

struct SBHttpResult
{
	bool ok;				// an answer came, whatever its status code
	int code;
	std::string error;		// why not, when !ok
	std::string body;
	std::vector< std::pair< std::string, std::string > > headers;
};

struct SBHttpRequest
{
	std::string method;		// upper case
	std::string url;
	std::string body;
	std::vector< std::pair< std::string, std::string > > headers;
	unsigned int maxBytes;	// of the answer
	int timeoutSeconds;
};

// Called on the main thread. Not called for a request that was cancelled.
typedef void (*SBHttpDone)( const SBHttpResult &result, void *pContext );
// Called instead of SBHttpDone when a request is cancelled, to free pContext
typedef void (*SBHttpDrop)( void *pContext );

// false with a reason when the request is not taken
bool SB_HttpQueue( const SBHttpRequest &request, SBHttpDone done, SBHttpDrop drop, void *pContext, std::string &error );

// hands over finished requests and starts waiting ones
void SB_HttpFrame();

// makes sb_http and sb_http_allow_local
void SB_HttpSettings();

// cancels everything and waits for the threads
void SB_HttpCancelAll();

#endif // SB_HTTP_H
