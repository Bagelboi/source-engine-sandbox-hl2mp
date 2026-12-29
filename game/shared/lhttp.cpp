//===========================================================================//
//
// Purpose: the Lua HTTP function, as in Garry's Mod:
//
//   HTTP{ url =, method =, headers =, parameters =, body =, type =, timeout =,
//         success = function( code, body, headers ), failed = function( reason ) }
//
// returns whether the request was queued, and why not. http.Fetch and
// http.Post are in lua/includes/modules/http.lua. The callbacks are kept in the
// registry of the state and run on the main thread.
//
//===========================================================================//

#include "cbase.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "sb_http.h"
#include "lhttp.h"
#include "igamesystem.h"

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

#define SB_HTTP_MAX_ANSWER		( 16 * 1024 * 1024 )
#define SB_HTTP_MAX_BODY		( 4 * 1024 * 1024 )
#define SB_HTTP_MAX_URL			4096
#define SB_HTTP_MAX_HEADERS		64

struct LuaRequest
{
	int success;
	int failed;
};

static void Drop( void *pContext )
{
	LuaRequest *pRequest = (LuaRequest *)pContext;
	if ( L )
	{
		luaL_unref( L, LUA_REGISTRYINDEX, pRequest->success );
		luaL_unref( L, LUA_REGISTRYINDEX, pRequest->failed );
	}
	delete pRequest;
}

static void Done( const SBHttpResult &result, void *pContext )
{
	LuaRequest *pRequest = (LuaRequest *)pContext;
	int ref = result.ok ? pRequest->success : pRequest->failed;
	if ( L && ref != LUA_NOREF && ref != LUA_REFNIL )
	{
		lua_rawgeti( L, LUA_REGISTRYINDEX, ref );
		if ( result.ok )
		{
			lua_pushinteger( L, result.code );
			lua_pushlstring( L, result.body.data(), result.body.size() );
			lua_newtable( L );
			for ( size_t i = 0; i < result.headers.size(); i++ )
			{
				lua_pushlstring( L, result.headers[i].second.data(), result.headers[i].second.size() );
				lua_setfield( L, -2, result.headers[i].first.c_str() );
			}
			luasrc_pcall( L, 3, 0, 0 );
		}
		else
		{
			lua_pushstring( L, result.error.c_str() );
			luasrc_pcall( L, 1, 0, 0 );
		}
	}
	Drop( pRequest );
}

// no control characters, so nothing can start a new line in the request
static bool Clean( const std::string &text )
{
	for ( size_t i = 0; i < text.size(); i++ )
	{
		unsigned char c = (unsigned char)text[i];
		if ( c < 32 || c == 127 )
			return false;
	}
	return true;
}

// a header name: a token
static bool Token( const std::string &name )
{
	for ( size_t i = 0; i < name.size(); i++ )
	{
		if ( !V_isalnum( name[i] ) && !strchr( "!#$%&'*+-.^_`|~", name[i] ) )
			return false;
	}
	return !name.empty() && name.size() <= 256;
}

// headers that say where a request goes or how long it is are not a script's
static bool Reserved( const std::string &name )
{
	static const char *const names[] = { "Host", "Content-Length", "Transfer-Encoding", "Connection", "Keep-Alive",
		"Upgrade", "Expect", "TE", "Trailer", "Via" };
	for ( int i = 0; i < ARRAYSIZE( names ); i++ )
	{
		if ( !V_stricmp( name.c_str(), names[i] ) )
			return true;
	}
	return !V_strnicmp( name.c_str(), "Proxy-", 6 ) || !V_strnicmp( name.c_str(), "Sec-", 4 );
}

// the field of the table at 1 as a string; false when it is something else
static bool Field( lua_State *L, const char *name, std::string &value )
{
	lua_getfield( L, 1, name );
	bool ok = lua_isnil( L, -1 ) || lua_isstring( L, -1 );
	if ( lua_isstring( L, -1 ) )
	{
		size_t length;
		const char *text = lua_tolstring( L, -1, &length );
		value.assign( text, length );
	}
	lua_pop( L, 1 );
	return ok;
}

static std::string Encode( const char *text, size_t length )
{
	std::string out;
	for ( size_t i = 0; i < length; i++ )
	{
		unsigned char c = (unsigned char)text[i];
		if ( V_isalnum( c ) || c == '-' || c == '_' || c == '.' || c == '~' )
			out += (char)c;
		else
		{
			char hex[4];
			V_snprintf( hex, sizeof( hex ), "%%%02X", c );
			out += hex;
		}
	}
	return out;
}

// reads the table at 1. NULL, or what is wrong with it. Nothing here can raise
// a Lua error, which would jump over the destructors
static const char *ReadRequest( lua_State *L, SBHttpRequest &request )
{
	std::string url, method = "GET", type;
	if ( !Field( L, "url", url ) || url.empty() )
		return "no url";
	if ( url.size() > SB_HTTP_MAX_URL || !Clean( url ) )
		return "the url has characters that are not allowed, or is too long";
	for ( size_t i = 0; i < url.size(); i++ )
	{
		if ( url[i] == ' ' )
			request.url += "%20";
		else
			request.url += url[i];
	}
	if ( V_strnicmp( url.c_str(), "http://", 7 ) && V_strnicmp( url.c_str(), "https://", 8 ) )
		return "only http and https addresses";

	if ( !Field( L, "method", method ) )
		return "the method is not a string";
	for ( size_t i = 0; i < method.size(); i++ )
		method[i] = (char)toupper( (unsigned char)method[i] );
	static const char *const methods[] = { "GET", "POST", "HEAD", "PUT", "DELETE", "PATCH", "OPTIONS" };
	int m = 0;
	while ( m < ARRAYSIZE( methods ) && method != methods[m] )
		m++;
	if ( m == ARRAYSIZE( methods ) )
		return "unknown method";
	request.method = method;

	bool hasType = false;
	lua_getfield( L, 1, "headers" );
	if ( lua_istable( L, -1 ) )
	{
		lua_pushnil( L );
		while ( lua_next( L, -2 ) )
		{
			if ( lua_type( L, -2 ) != LUA_TSTRING || !lua_isstring( L, -1 ) || request.headers.size() >= SB_HTTP_MAX_HEADERS )
			{
				lua_pop( L, 3 );
				return "bad headers";
			}
			size_t nameLength, valueLength;
			const char *name = lua_tolstring( L, -2, &nameLength );
			const char *value = lua_tolstring( L, -1, &valueLength );
			std::string header( name, nameLength ), content( value, valueLength );
			lua_pop( L, 1 );
			if ( !Token( header ) || !Clean( content ) || content.size() > 8192 || Reserved( header ) )
			{
				lua_pop( L, 2 );
				return "a header is not allowed";
			}
			hasType = hasType || !V_stricmp( header.c_str(), "Content-Type" );
			request.headers.push_back( std::make_pair( header, content ) );
		}
	}
	lua_pop( L, 1 );

	if ( !Field( L, "body", request.body ) )
		return "the body is not a string";

	// parameters: the body of a POST, PUT or PATCH without one, else the query
	std::string query;
	lua_getfield( L, 1, "parameters" );
	if ( lua_istable( L, -1 ) )
	{
		lua_pushnil( L );
		while ( lua_next( L, -2 ) )
		{
			int kind = lua_type( L, -1 );
			if ( lua_type( L, -2 ) != LUA_TSTRING || ( kind != LUA_TSTRING && kind != LUA_TNUMBER && kind != LUA_TBOOLEAN ) ||
				 query.size() > SB_HTTP_MAX_BODY )
			{
				lua_pop( L, 3 );
				return "bad parameters";
			}
			size_t nameLength, valueLength = 0;
			const char *name = lua_tolstring( L, -2, &nameLength );
			const char *value = kind == LUA_TBOOLEAN ? ( lua_toboolean( L, -1 ) ? "true" : "false" ) : lua_tolstring( L, -1, &valueLength );
			if ( kind == LUA_TBOOLEAN )
				valueLength = strlen( value );
			if ( !query.empty() )
				query += '&';
			query += Encode( name, nameLength ) + "=" + Encode( value, valueLength );
			lua_pop( L, 1 );
		}
	}
	lua_pop( L, 1 );

	bool sends = method == "POST" || method == "PUT" || method == "PATCH";
	if ( !query.empty() )
	{
		if ( sends && request.body.empty() )
		{
			request.body = query;
			type = "application/x-www-form-urlencoded";
		}
		else
		{
			size_t fragment = request.url.find( '#' );
			if ( fragment != std::string::npos )
				request.url.resize( fragment );
			request.url += request.url.find( '?' ) == std::string::npos ? "?" : "&";
			request.url += query;
		}
	}
	if ( !Field( L, "type", type ) || !Clean( type ) || type.size() > 256 )
		return "the content type is not allowed";
	if ( !hasType && !request.body.empty() )
		request.headers.push_back( std::make_pair( std::string( "Content-Type" ), type.empty() ? std::string( "text/plain; charset=utf-8" ) : type ) );
	if ( request.body.size() > SB_HTTP_MAX_BODY )
		return "the body is too large";

	request.maxBytes = SB_HTTP_MAX_ANSWER;
	lua_getfield( L, 1, "timeout" );
	double timeout = lua_isnumber( L, -1 ) ? lua_tonumber( L, -1 ) : 60;
	lua_pop( L, 1 );
	request.timeoutSeconds = timeout >= 1 ? ( timeout <= 300 ? (int)timeout : 300 ) : 1;
	return NULL;
}

static int Callback( lua_State *L_, const char *name )
{
	lua_getfield( L_, 1, name );
	if ( !lua_isfunction( L_, -1 ) )
	{
		lua_pop( L_, 1 );
		return LUA_NOREF;
	}
	// kept by the main state: the one calling may be a coroutine
	if ( L_ != L )
		lua_xmove( L_, L, 1 );
	return luaL_ref( L, LUA_REGISTRYINDEX );
}

static int luasrc_HTTP( lua_State *L_ )
{
	luaL_checktype( L_, 1, LUA_TTABLE );
	lua_settop( L_, 1 );
	SBHttpRequest request;
	std::string error;
	const char *wrong = ReadRequest( L_, request );
	if ( !wrong )
	{
		LuaRequest *pRequest = new LuaRequest;
		pRequest->success = Callback( L_, "success" );
		pRequest->failed = Callback( L_, "failed" );
		if ( SB_HttpQueue( request, Done, Drop, pRequest, error ) )
		{
			lua_pushboolean( L_, 1 );
			return 1;
		}
		Drop( pRequest );
		wrong = error.c_str();
	}
	lua_pushboolean( L_, 0 );
	lua_pushstring( L_, wrong );
	return 2;
}

static const luaL_Reg httplib[] = {
	{ "HTTP", luasrc_HTTP },
	{ NULL, NULL }
};

LUALIB_API int luaopen_SBHttp( lua_State *L_ )
{
	luaL_register( L_, "_G", httplib );
	lua_pop( L_, 1 );
	return 0;
}

//-----------------------------------------------------------------------------
// hands finished requests over, on the main thread
//-----------------------------------------------------------------------------
class CSBHttpSystem : public CAutoGameSystemPerFrame
{
public:
	CSBHttpSystem() : CAutoGameSystemPerFrame( "CSBHttpSystem" ) {}
#ifdef CLIENT_DLL
	virtual void Update( float frametime ) { SB_HttpFrame(); }
#else
	virtual void FrameUpdatePostEntityThink() { SB_HttpFrame(); }
#endif
	// so the variables are there to be set before the first request
	virtual void PostInit() { SB_HttpSettings(); }
	virtual void Shutdown() { SB_HttpCancelAll(); }
};
static CSBHttpSystem s_SBHttpSystem;
