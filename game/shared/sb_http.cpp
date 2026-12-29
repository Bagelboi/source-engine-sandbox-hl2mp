//===========================================================================//
//
// Purpose: see sb_http.h. Each request has a thread of its own, which alone
//          touches its WinHTTP handles: the session is asynchronous, so the
//          thread waits for an operation and the cancel event at once.
//
//          WinHTTP follows no redirect by itself here. Every hop is checked
//          again, and the check is on the address WinHTTP is about to connect
//          to, not on the name in the URL.
//
//===========================================================================//

#ifdef _WIN32
// before the engine headers, which redefine names the Windows headers use
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <winhttp.h>
#endif

#include <string.h>
#include <stdlib.h>
#include <deque>

#include "sb_http.h"
#include "tier1/convar.h"
#include "tier1/strtools.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

#define SB_HTTP_MAX_RUNNING		6
#define SB_HTTP_MAX_WAITING		64
#define SB_HTTP_MAX_REDIRECTS	5

#include "icvar.h"

// The client and server DLLs would each have a variable of its own under these
// names, as they are not replicated (a server must not set them on its
// players). So whichever DLL comes first makes them and the other uses those.
// The ConVar bindings refuse them to scripts.
static ConVar *Setting( const char *pName, const char *pDefault, const char *pHelp )
{
	ConVar *pVar = g_pCVar->FindVar( pName );
	return pVar ? pVar : new ConVar( pName, pDefault, FCVAR_DONTRECORD, pHelp );
}

static ConVar *s_pEnabled, *s_pAllowLocal;

void SB_HttpSettings()
{
	if ( s_pEnabled || !g_pCVar )
		return;
	s_pEnabled = Setting( "sb_http", "1", "Lets Lua scripts make HTTP requests." );
	s_pAllowLocal = Setting( "sb_http_allow_local", "0",
		"Lets script HTTP requests reach this computer and the local network. For developing only." );
}

#ifdef _WIN32

//-----------------------------------------------------------------------------
// Addresses
//-----------------------------------------------------------------------------
static bool PublicV4( const unsigned char *a )
{
	if ( a[0] == 0 || a[0] == 10 || a[0] == 127 || a[0] >= 224 )
		return false;
	if ( a[0] == 100 && ( a[1] & 0xC0 ) == 64 )			// shared, 100.64/10
		return false;
	if ( a[0] == 169 && a[1] == 254 )
		return false;
	if ( a[0] == 172 && ( a[1] & 0xF0 ) == 16 )
		return false;
	if ( a[0] == 192 && a[1] == 168 )
		return false;
	if ( a[0] == 192 && a[1] == 0 && ( a[2] == 0 || a[2] == 2 ) )
		return false;
	if ( a[0] == 192 && a[1] == 88 && a[2] == 99 )
		return false;
	if ( a[0] == 198 && ( a[1] == 18 || a[1] == 19 || ( a[1] == 51 && a[2] == 100 ) ) )
		return false;
	if ( a[0] == 203 && a[1] == 0 && a[2] == 113 )
		return false;
	return true;
}

static bool PublicV6( const unsigned char *a )
{
	static const unsigned char mapped[12] = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff, 0xff };
	if ( !memcmp( a, mapped, 12 ) )
		return PublicV4( a + 12 );
	// only global unicast, 2000::/3
	if ( ( a[0] & 0xE0 ) != 0x20 )
		return false;
	// Teredo, documentation and 6to4 carry or stand for other addresses
	if ( a[0] == 0x20 && a[1] == 0x01 && ( ( a[2] == 0 && a[3] == 0 ) || ( a[2] == 0x0d && a[3] == 0xb8 ) ) )
		return false;
	if ( a[0] == 0x20 && a[1] == 0x02 )
		return false;
	if ( a[0] == 0x3f && a[1] == 0xff && ( a[2] & 0xF0 ) == 0 )
		return false;
	return true;
}

// an address written out, as WinHTTP reports it
static bool PublicAddress( const wchar_t *text )
{
	wchar_t address[64];
	wcsncpy( address, text, 63 );
	address[63] = 0;
	wchar_t *start = address[0] == L'[' ? address + 1 : address;
	if ( wchar_t *end = wcschr( start, L']' ) )
		*end = 0;
	if ( wchar_t *zone = wcschr( start, L'%' ) )
		*zone = 0;
	IN_ADDR v4;
	IN6_ADDR v6;
	if ( InetPtonW( AF_INET, start, &v4 ) == 1 )
		return PublicV4( (const unsigned char *)&v4 );
	if ( InetPtonW( AF_INET6, start, &v6 ) == 1 )
		return PublicV6( (const unsigned char *)&v6 );
	return false;
}

//-----------------------------------------------------------------------------
// One request
//-----------------------------------------------------------------------------
struct Job
{
	SBHttpRequest request;
	SBHttpResult result;
	SBHttpDone done;
	SBHttpDrop drop;
	void *context;
	bool allowLocal;

	HANDLE thread;
	HANDLE cancel;			// manual reset
	HANDLE step;			// an operation finished
	HANDLE closed;			// the request handle is gone
	HANDLE finished;		// the thread has nothing more to do

	// written by the callback
	CRITICAL_SECTION lock;
	HINTERNET handle;
	DWORD status;
	DWORD length;
	DWORD failure;
	bool blocked;
};

static void CloseRequest( Job *job )
{
	EnterCriticalSection( &job->lock );
	HINTERNET handle = job->handle;
	job->handle = NULL;
	LeaveCriticalSection( &job->lock );
	if ( handle )
		WinHttpCloseHandle( handle );
}

static void CALLBACK Progress( HINTERNET handle, DWORD_PTR context, DWORD status, LPVOID info, DWORD length )
{
	Job *job = (Job *)context;
	if ( !job )
		return;
	switch ( status )
	{
	case WINHTTP_CALLBACK_STATUS_CONNECTING_TO_SERVER:
		// before the connection is made: closing the handle stops it
		if ( !job->allowLocal && ( !info || !PublicAddress( (const wchar_t *)info ) ) )
		{
			job->blocked = true;
			CloseRequest( job );
			SetEvent( job->step );
		}
		break;
	case WINHTTP_CALLBACK_STATUS_SENDING_REQUEST:
		// and again for the connection that is about to carry the request
		if ( !job->allowLocal && !job->blocked )
		{
			WINHTTP_CONNECTION_INFO connection;
			DWORD size = sizeof( connection );
			bool ok = false;
			if ( WinHttpQueryOption( handle, WINHTTP_OPTION_CONNECTION_INFO, &connection, &size ) )
			{
				const sockaddr *remote = (const sockaddr *)&connection.RemoteAddress;
				if ( remote->sa_family == AF_INET )
					ok = PublicV4( (const unsigned char *)&( (const sockaddr_in *)remote )->sin_addr );
				else if ( remote->sa_family == AF_INET6 )
					ok = PublicV6( (const unsigned char *)&( (const sockaddr_in6 *)remote )->sin6_addr );
			}
			if ( !ok )
			{
				job->blocked = true;
				CloseRequest( job );
				SetEvent( job->step );
			}
		}
		break;
	case WINHTTP_CALLBACK_STATUS_SENDREQUEST_COMPLETE:
	case WINHTTP_CALLBACK_STATUS_HEADERS_AVAILABLE:
	case WINHTTP_CALLBACK_STATUS_WRITE_COMPLETE:
		SetEvent( job->step );
		break;
	case WINHTTP_CALLBACK_STATUS_READ_COMPLETE:
		job->length = length;
		SetEvent( job->step );
		break;
	case WINHTTP_CALLBACK_STATUS_REQUEST_ERROR:
		job->failure = info ? ( (WINHTTP_ASYNC_RESULT *)info )->dwError : ERROR_WINHTTP_INTERNAL_ERROR;
		SetEvent( job->step );
		break;
	case WINHTTP_CALLBACK_STATUS_HANDLE_CLOSING:
		// sent for the session and connection handles too
		DWORD type = 0, size = sizeof( type );
		if ( !WinHttpQueryOption( handle, WINHTTP_OPTION_HANDLE_TYPE, &type, &size ) || type == WINHTTP_HANDLE_TYPE_REQUEST )
			SetEvent( job->closed );
		break;
	}
}

static std::string ErrorText( DWORD code )
{
	switch ( code )
	{
	case ERROR_WINHTTP_NAME_NOT_RESOLVED:	return "the host name was not found";
	case ERROR_WINHTTP_CANNOT_CONNECT:		return "cannot connect";
	case ERROR_WINHTTP_TIMEOUT:				return "timed out";
	case ERROR_WINHTTP_SECURE_FAILURE:		return "the server's certificate or TLS connection was not accepted";
	case ERROR_WINHTTP_CONNECTION_ERROR:	return "the connection broke";
	case ERROR_WINHTTP_INVALID_SERVER_RESPONSE:	return "the server's answer was not HTTP";
	}
	char buf[64];
	V_snprintf( buf, sizeof( buf ), "the request failed (WinHTTP %lu)", (unsigned long)code );
	return buf;
}

static std::wstring Wide( const std::string &text )
{
	int count = MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), NULL, 0 );
	std::wstring wide( count, 0 );
	if ( count )
		MultiByteToWideChar( CP_UTF8, 0, text.data(), (int)text.size(), &wide[0], count );
	return wide;
}

static std::string Narrow( const wchar_t *text, int length )
{
	int count = WideCharToMultiByte( CP_UTF8, 0, text, length, NULL, 0, NULL, NULL );
	std::string narrow( count, 0 );
	if ( count )
		WideCharToMultiByte( CP_UTF8, 0, text, length, &narrow[0], count, NULL, NULL );
	return narrow;
}

// waits for the callback; false when cancelled, too late or blocked
static bool Await( Job *job, ULONGLONG deadline )
{
	ULONGLONG now = GetTickCount64();
	HANDLE handles[2] = { job->cancel, job->step };
	DWORD result = now >= deadline ? WAIT_TIMEOUT : WaitForMultipleObjects( 2, handles, FALSE, (DWORD)( deadline - now ) );
	if ( job->blocked )
		job->result.error = "the address is not a public one";
	else if ( result == WAIT_OBJECT_0 )
		job->result.error = "cancelled";
	else if ( result == WAIT_TIMEOUT )
		job->result.error = "timed out";
	else if ( job->failure )
		job->result.error = ErrorText( job->failure );
	else
		return true;
	return false;
}

static bool Header( HINTERNET request, DWORD what, std::wstring &value )
{
	DWORD size = 0;
	WinHttpQueryHeaders( request, what, WINHTTP_HEADER_NAME_BY_INDEX, WINHTTP_NO_OUTPUT_BUFFER, &size, WINHTTP_NO_HEADER_INDEX );
	if ( GetLastError() != ERROR_INSUFFICIENT_BUFFER || size > 256 * 1024 )
		return false;
	value.assign( size / sizeof( wchar_t ), 0 );
	if ( !WinHttpQueryHeaders( request, what, WINHTTP_HEADER_NAME_BY_INDEX, &value[0], &size, WINHTTP_NO_HEADER_INDEX ) )
		return false;
	value.resize( size / sizeof( wchar_t ) );
	return true;
}

// one hop. true when job->result is the answer or an error; false to follow
// the redirect now in location
static bool Hop( Job *job, HINTERNET session, const std::wstring &url, std::string &method, std::string &body,
				 std::wstring &location, ULONGLONG deadline )
{
	URL_COMPONENTS parts;
	memset( &parts, 0, sizeof( parts ) );
	parts.dwStructSize = sizeof( parts );
	parts.dwSchemeLength = parts.dwHostNameLength = parts.dwUrlPathLength = parts.dwExtraInfoLength =
		parts.dwUserNameLength = parts.dwPasswordLength = (DWORD)-1;
	if ( !WinHttpCrackUrl( url.c_str(), (DWORD)url.size(), 0, &parts ) ||
		 ( parts.nScheme != INTERNET_SCHEME_HTTP && parts.nScheme != INTERNET_SCHEME_HTTPS ) || !parts.dwHostNameLength )
	{
		job->result.error = "not an http or https address";
		return true;
	}
	if ( parts.dwUserNameLength || parts.dwPasswordLength )
	{
		job->result.error = "a user name in the address is not allowed";
		return true;
	}

	std::wstring host( parts.lpszHostName, parts.dwHostNameLength );
	std::wstring path( parts.lpszUrlPath, parts.dwUrlPathLength );
	path.append( parts.lpszExtraInfo, parts.dwExtraInfoLength );
	size_t fragment = path.find( L'#' );
	if ( fragment != std::wstring::npos )
		path.resize( fragment );
	if ( path.empty() )
		path = L"/";

	HINTERNET connect = WinHttpConnect( session, host.c_str(), parts.nPort, 0 );
	HINTERNET request = connect ? WinHttpOpenRequest( connect, Wide( method ).c_str(), path.c_str(), NULL, WINHTTP_NO_REFERER,
		WINHTTP_DEFAULT_ACCEPT_TYPES, parts.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0 ) : NULL;
	if ( !request )
	{
		job->result.error = ErrorText( GetLastError() );
		if ( connect )
			WinHttpCloseHandle( connect );
		return true;
	}

	job->handle = request;
	job->failure = 0;
	ResetEvent( job->step );
	ResetEvent( job->closed );

	// no cookies, no automatic logon, one connection for one request
	DWORD disable = WINHTTP_DISABLE_COOKIES | WINHTTP_DISABLE_REDIRECTS | WINHTTP_DISABLE_AUTHENTICATION | WINHTTP_DISABLE_KEEP_ALIVE;
	DWORD logon = WINHTTP_AUTOLOGON_SECURITY_LEVEL_HIGH;
	DWORD_PTR context = (DWORD_PTR)job;
	bool finished = true;
	do
	{
		if ( !WinHttpSetOption( request, WINHTTP_OPTION_DISABLE_FEATURE, &disable, sizeof( disable ) ) ||
			 !WinHttpSetOption( request, WINHTTP_OPTION_AUTOLOGON_POLICY, &logon, sizeof( logon ) ) ||
			 !WinHttpSetOption( request, WINHTTP_OPTION_CONTEXT_VALUE, &context, sizeof( context ) ) )
		{
			job->result.error = ErrorText( GetLastError() );
			break;
		}

		std::wstring headers;
		for ( size_t i = 0; i < job->request.headers.size(); i++ )
			headers += Wide( job->request.headers[i].first ) + L": " + Wide( job->request.headers[i].second ) + L"\r\n";

		if ( !WinHttpSendRequest( request, headers.empty() ? WINHTTP_NO_ADDITIONAL_HEADERS : headers.c_str(),
				(DWORD)-1L, body.empty() ? WINHTTP_NO_REQUEST_DATA : (LPVOID)body.data(), (DWORD)body.size(),
				(DWORD)body.size(), context ) )
		{
			job->result.error = job->blocked ? "the address is not a public one" : ErrorText( GetLastError() );
			break;
		}
		if ( !Await( job, deadline ) )
			break;
		if ( !WinHttpReceiveResponse( request, NULL ) )
		{
			job->result.error = ErrorText( GetLastError() );
			break;
		}
		if ( !Await( job, deadline ) )
			break;

		DWORD code = 0, size = sizeof( code );
		WinHttpQueryHeaders( request, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX,
			&code, &size, WINHTTP_NO_HEADER_INDEX );

		if ( ( code == 301 || code == 302 || code == 303 || code == 307 || code == 308 ) &&
			 Header( request, WINHTTP_QUERY_LOCATION, location ) && !location.empty() )
		{
			// as browsers do
			if ( code == 303 ? method != "HEAD" : ( code != 307 && code != 308 && method == "POST" ) )
			{
				method = "GET";
				body.clear();
			}
			finished = false;
			break;
		}

		std::wstring raw;
		if ( Header( request, WINHTTP_QUERY_RAW_HEADERS_CRLF, raw ) )
		{
			// the first line is the status
			size_t start = raw.find( L"\r\n" );
			while ( start != std::wstring::npos && start + 2 < raw.size() && job->result.headers.size() < 128 )
			{
				start += 2;
				size_t end = raw.find( L"\r\n", start );
				std::wstring line = raw.substr( start, end == std::wstring::npos ? end : end - start );
				size_t colon = line.find( L':' );
				if ( colon != std::wstring::npos && colon > 0 )
				{
					size_t value = line.find_first_not_of( L" \t", colon + 1 );
					job->result.headers.push_back( std::make_pair( Narrow( line.data(), (int)colon ),
						value == std::wstring::npos ? std::string() : Narrow( line.data() + value, (int)( line.size() - value ) ) ) );
				}
				start = end;
			}
		}

		std::vector< char > chunk( 64 * 1024 );
		bool complete = false;
		while ( method != "HEAD" )
		{
			job->length = 0;
			if ( !WinHttpReadData( request, &chunk[0], (DWORD)chunk.size(), NULL ) )
			{
				job->result.error = ErrorText( GetLastError() );
				break;
			}
			if ( !Await( job, deadline ) )
				break;
			if ( !job->length )
			{
				complete = true;
				break;
			}
			if ( job->result.body.size() + job->length > job->request.maxBytes )
			{
				job->result.error = "the answer is too large";
				break;
			}
			job->result.body.append( &chunk[0], job->length );
		}
		if ( method == "HEAD" || complete )
		{
			job->result.ok = true;
			job->result.code = (int)code;
		}
		else
			job->result.body.clear();

		// the read buffer is WinHTTP's until the handle is closed
		CloseRequest( job );
		WaitForSingleObject( job->closed, 30000 );
	} while ( false );

	if ( job->handle )
	{
		CloseRequest( job );
		WaitForSingleObject( job->closed, 30000 );
	}
	else if ( job->blocked )
		WaitForSingleObject( job->closed, 30000 );
	WinHttpCloseHandle( connect );
	return finished;
}

static DWORD WINAPI Run( LPVOID parameter )
{
	Job *job = (Job *)parameter;
	ULONGLONG deadline = GetTickCount64() + (ULONGLONG)job->request.timeoutSeconds * 1000;

	// no proxy: the address checked has to be the server's own
	HINTERNET session = WinHttpOpen( L"hl2sb", WINHTTP_ACCESS_TYPE_NO_PROXY, WINHTTP_NO_PROXY_NAME,
		WINHTTP_NO_PROXY_BYPASS, WINHTTP_FLAG_ASYNC );
	if ( !session || WinHttpSetStatusCallback( session, Progress, WINHTTP_CALLBACK_FLAG_ALL_NOTIFICATIONS, 0 ) == WINHTTP_INVALID_STATUS_CALLBACK )
	{
		job->result.error = ErrorText( GetLastError() );
	}
	else
	{
		std::wstring url = Wide( job->request.url ), location;
		std::string method = job->request.method, body = job->request.body;
		for ( int redirects = 0; ; redirects++ )
		{
			if ( Hop( job, session, url, method, body, location, deadline ) )
				break;
			if ( redirects >= SB_HTTP_MAX_REDIRECTS )
			{
				job->result.error = "too many redirects";
				break;
			}
			// the new address may be relative
			if ( location.find( L"://" ) == std::wstring::npos )
			{
				size_t scheme = url.find( L"://" ) + 3;
				size_t path = url.find_first_of( L"/?#", scheme );
				if ( location.compare( 0, 2, L"//" ) == 0 )
					location = url.substr( 0, scheme - 2 ) + location;
				else if ( location[0] == L'/' )
					location = url.substr( 0, path ) + location;
				else
				{
					std::wstring base = url.substr( 0, url.find_first_of( L"?#" ) );
					size_t slash = base.rfind( L'/' );
					location = ( slash == std::wstring::npos || slash < scheme ) ? base + L"/" + location : base.substr( 0, slash + 1 ) + location;
				}
			}
			url = location;
		}
	}
	if ( session )
	{
		WinHttpSetStatusCallback( session, NULL, WINHTTP_CALLBACK_FLAG_ALL_NOTIFICATIONS, 0 );
		WinHttpCloseHandle( session );
	}
	SetEvent( job->finished );
	return 0;
}

//-----------------------------------------------------------------------------
// The queue, used by the main thread only
//-----------------------------------------------------------------------------
static std::vector< Job * > s_Running;
static std::deque< Job * > s_Waiting;

static void Free( Job *job )
{
	if ( job->thread )
	{
		WaitForSingleObject( job->thread, INFINITE );
		CloseHandle( job->thread );
	}
	CloseHandle( job->cancel );
	CloseHandle( job->step );
	CloseHandle( job->closed );
	CloseHandle( job->finished );
	DeleteCriticalSection( &job->lock );
	delete job;
}

static void StartWaiting()
{
	while ( (int)s_Running.size() < SB_HTTP_MAX_RUNNING && !s_Waiting.empty() )
	{
		Job *job = s_Waiting.front();
		s_Waiting.pop_front();
		job->thread = CreateThread( NULL, 0, Run, job, 0, NULL );
		if ( !job->thread )
		{
			job->result.error = "no thread for the request";
			SetEvent( job->finished );
		}
		s_Running.push_back( job );
	}
}

bool SB_HttpQueue( const SBHttpRequest &request, SBHttpDone done, SBHttpDrop drop, void *pContext, std::string &error )
{
	SB_HttpSettings();
	if ( !s_pEnabled || !s_pEnabled->GetBool() )
	{
		error = "HTTP is turned off (sb_http 0)";
		return false;
	}
	if ( (int)s_Waiting.size() >= SB_HTTP_MAX_WAITING )
	{
		error = "too many requests are waiting";
		return false;
	}
	Job *job = new Job;
	job->request = request;
	job->result.ok = false;
	job->result.code = 0;
	job->done = done;
	job->drop = drop;
	job->context = pContext;
	job->allowLocal = s_pAllowLocal->GetBool();
	job->thread = NULL;
	job->cancel = CreateEventW( NULL, TRUE, FALSE, NULL );
	job->step = CreateEventW( NULL, FALSE, FALSE, NULL );
	job->closed = CreateEventW( NULL, FALSE, FALSE, NULL );
	job->finished = CreateEventW( NULL, TRUE, FALSE, NULL );
	InitializeCriticalSection( &job->lock );
	job->handle = NULL;
	job->status = job->length = job->failure = 0;
	job->blocked = false;
	s_Waiting.push_back( job );
	StartWaiting();
	return true;
}

void SB_HttpFrame()
{
	// one at a time: a callback may queue requests or end the level
	for ( size_t i = 0; i < s_Running.size(); i++ )
	{
		Job *job = s_Running[i];
		if ( WaitForSingleObject( job->finished, 0 ) != WAIT_OBJECT_0 )
			continue;
		s_Running.erase( s_Running.begin() + i );
		job->done( job->result, job->context );
		Free( job );
		break;
	}
	StartWaiting();
}

void SB_HttpCancelAll()
{
	std::vector< Job * > jobs( s_Running );
	jobs.insert( jobs.end(), s_Waiting.begin(), s_Waiting.end() );
	s_Running.clear();
	s_Waiting.clear();
	for ( size_t i = 0; i < jobs.size(); i++ )
		SetEvent( jobs[i]->cancel );
	for ( size_t i = 0; i < jobs.size(); i++ )
	{
		SBHttpDrop drop = jobs[i]->drop;
		void *context = jobs[i]->context;
		Free( jobs[i] );
		if ( drop )
			drop( context );
	}
}

#else // !_WIN32

bool SB_HttpQueue( const SBHttpRequest &request, SBHttpDone done, SBHttpDrop drop, void *pContext, std::string &error )
{
	error = "HTTP is only there on Windows";
	return false;
}
void SB_HttpFrame() {}
void SB_HttpCancelAll() {}

#endif // _WIN32
