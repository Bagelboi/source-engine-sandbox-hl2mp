//===========================================================================//
//
// Purpose: text between the client and server Lua states:
//
//   sbnet.SendToServer( name, text )      client
//   sbnet.Send( player or nil, name, text )  server
//   sbnet.Receive( name, function( player, text ) end )
//
// A message is cut into chunks. To a client they go as "SBNet" user messages,
// to the server as "sbnet" KeyValues commands. Both ends treat what arrives as
// hostile: sizes and offsets are checked before anything is kept, unfinished
// transfers are counted and time out, and a player who sends too much is
// ignored. Nothing in a message is ever run.
//
//===========================================================================//

#include "cbase.h"
#include "igamesystem.h"
#include "luamanager.h"
#include "luasrclib.h"
#include "sb_net.h"
#include "sb_extras_core.h"
#include "inetchannel.h"
#ifdef CLIENT_DLL
#include "usermessages.h"
#else
#include "lbaseentity_shared.h"
#include "lbaseplayer_shared.h"
#include "recipientfilter.h"
#endif
#include <deque>
#include <map>
#include <memory>
#include <string>

// memdbgon must be the last include file in a .cpp file!!!
#include "tier0/memdbgon.h"

#define SB_NET_MAX_TEXT			( 256 * 1024 )
#define SB_NET_MAX_NAME			64
#define SB_NET_MAX_MESSAGE		( 1 + SB_NET_MAX_NAME + SB_NET_MAX_TEXT )
#define SB_NET_MAX_DATA			( 32 * 1024 * 1024 + 64 )	// the module's
#define SB_NET_HEADER			11		// kind, id, total, offset
#define SB_NET_DOWN_CHUNK		240		// a user message holds 255 bytes
#define SB_NET_UP_CHUNK			1500
// Once a client is in the game the engine leaves only 4000 bytes for its
// reliable data between two packets, and 8 KB for the server's to it. A channel
// that overflows sends nothing any more, so a chunk is only added while what
// is already there leaves room
#define SB_NET_UP_ROOM			2600
#define SB_NET_DOWN_ROOM		4000
#define SB_NET_DOWN_RATE		( 128 * 1024 )	// bytes a second to one client

enum { KIND_MESSAGE = 0, KIND_DATA = 1, KIND_ABORT = 0x80 };

static const char s_Base64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

static void Put( std::string &out, unsigned int value, int bytes )
{
	for ( int i = 0; i < bytes; i++ )
		out += (char)( value >> ( i * 8 ) );
}

static unsigned int Get( const unsigned char *p, int bytes )
{
	unsigned int value = 0;
	for ( int i = 0; i < bytes; i++ )
		value |= (unsigned int)p[i] << ( i * 8 );
	return value;
}

// bytes of reliable data waiting for the next packet, or -1 without a channel
static int Buffered( INetChannelInfo *pInfo )
{
	// the engine's channels are what implements the information
	INetChannel *pChannel = static_cast< INetChannel * >( pInfo );
	return pChannel ? ( pChannel->GetNumBitsWritten( true ) + 7 ) / 8 : -1;
}

// a warning a second at most, so a flood is not a flood of console lines
static void Refused( const char *pWhy, int player )
{
	static double s_flNext;
	if ( Plat_FloatTime() < s_flNext )
		return;
	s_flNext = Plat_FloatTime() + 1;
	if ( player )
		Warning( "sbnet: refused a message from player %d: %s\n", player, pWhy );
	else
		Warning( "sbnet: refused a message from the server: %s\n", pWhy );
}

static bool GoodName( const char *name, size_t length )
{
	if ( length < 1 || length > SB_NET_MAX_NAME )
		return false;
	for ( size_t i = 0; i < length; i++ )
	{
		unsigned char c = (unsigned char)name[i];
		if ( c <= 32 || c >= 127 )
			return false;
	}
	return true;
}

//-----------------------------------------------------------------------------
// What is being sent
//-----------------------------------------------------------------------------
struct Outgoing
{
	std::shared_ptr< const std::string > data;
	unsigned int sent;
	unsigned int id;
	int kind;
	int blob;
};

typedef std::deque< Outgoing > Queue;

static unsigned short s_nTransfer;

static size_t Waiting( const Queue &queue )
{
	size_t bytes = 0;
	for ( size_t i = 0; i < queue.size(); i++ )
		bytes += queue[i].data->size() - queue[i].sent;
	return bytes;
}

static void MakeChunk( const Outgoing &out, unsigned int chunk, std::string &packet )
{
	packet.clear();
	Put( packet, out.kind, 1 );
	Put( packet, out.id, 2 );
	Put( packet, (unsigned int)out.data->size(), 4 );
	Put( packet, out.sent, 4 );
	packet.append( *out.data, out.sent, chunk );
}

//-----------------------------------------------------------------------------
// What is arriving from one peer
//-----------------------------------------------------------------------------
struct Incoming
{
	std::string data;
	unsigned int total;
	double last;
};

typedef std::map< unsigned int, Incoming > Transfers;	// by kind and id

static void Expire( Transfers &transfers, double seconds )
{
	double now = Plat_FloatTime();
	for ( Transfers::iterator it = transfers.begin(); it != transfers.end(); )
	{
		if ( now - it->second.last > seconds )
			transfers.erase( it++ );
		else
			++it;
	}
}

static int CountKind( const Transfers &transfers, int kind )
{
	int count = 0;
	for ( Transfers::const_iterator it = transfers.begin(); it != transfers.end(); ++it )
		count += (int)( it->first >> 16 ) == kind;
	return count;
}

// adds a chunk whose header has been read. True when the transfer is complete,
// then it is in out and forgotten
static bool Assemble( Transfers &transfers, unsigned int key, unsigned int total, unsigned int offset,
					  const unsigned char *bytes, size_t length, int most, int player, std::string &out )
{
	Transfers::iterator it = transfers.find( key );
	if ( it == transfers.end() )
	{
		// the rest of a transfer that was refused or timed out
		if ( offset != 0 )
			return false;
		if ( CountKind( transfers, key >> 16 ) >= most )
		{
			Refused( "too many unfinished transfers", player );
			return false;
		}
		it = transfers.insert( std::make_pair( key, Incoming() ) ).first;
		it->second.total = total;
	}
	Incoming &in = it->second;
	// in order, and never more than was announced
	if ( total != in.total || offset != in.data.size() || !length || length > in.total - in.data.size() )
	{
		Refused( "a broken transfer", player );
		transfers.erase( it );
		return false;
	}
	in.data.append( (const char *)bytes, length );
	in.last = Plat_FloatTime();
	if ( in.data.size() < in.total )
		return false;
	out.swap( in.data );
	transfers.erase( it );
	return true;
}

//-----------------------------------------------------------------------------
// The receivers, a table in the registry under a key scripts cannot name
//-----------------------------------------------------------------------------
static char s_ReceiversKey;

static void PushReceivers( lua_State *L_ )
{
	lua_pushlightuserdata( L_, &s_ReceiversKey );
	lua_rawget( L_, LUA_REGISTRYINDEX );
	if ( lua_istable( L_, -1 ) )
		return;
	lua_pop( L_, 1 );
	lua_newtable( L_ );
	lua_pushlightuserdata( L_, &s_ReceiversKey );
	lua_pushvalue( L_, -2 );
	lua_rawset( L_, LUA_REGISTRYINDEX );
}

// a complete message: name length, name, text
static void Deliver( int player, const std::string &message )
{
	if ( !luasrc_canhook() || message.empty() )
		return;
	size_t length = (unsigned char)message[0];
	if ( message.size() < 1 + length || !GoodName( message.data() + 1, length ) ||
		 message.size() - 1 - length > SB_NET_MAX_TEXT )
	{
		Refused( "a broken message", player );
		return;
	}
	int top = lua_gettop( L );
	PushReceivers( L );
	lua_pushlstring( L, message.data() + 1, length );
	lua_rawget( L, -2 );
	if ( lua_isfunction( L, -1 ) )
	{
#ifdef CLIENT_DLL
		lua_pushnil( L );
#else
		lua_pushplayer( L, UTIL_PlayerByIndex( player ) );
#endif
		lua_pushlstring( L, message.data() + 1 + length, message.size() - 1 - length );
		luasrc_pcall( L, 2, 0, 0 );
	}
	else
		DevMsg( "sbnet: nothing receives \"%.*s\"\n", (int)length, message.data() + 1 );
	lua_settop( L, top );
}

// the name and text at index and index + 1. Raises for wrong types, returns why
// not for what is too much
static const char *ReadMessage( lua_State *L_, int index, std::shared_ptr< const std::string > &out )
{
	size_t nameLength, textLength;
	const char *name = luaL_checklstring( L_, index, &nameLength );
	const char *text = luaL_checklstring( L_, index + 1, &textLength );
	luaL_argcheck( L_, GoodName( name, nameLength ), index, "a name of 1 to 64 characters without spaces" );
	if ( textLength > SB_NET_MAX_TEXT )
		return "the text is too long";
	std::string *message = new std::string;
	message->reserve( 1 + nameLength + textLength );
	*message += (char)nameLength;
	message->append( name, nameLength );
	message->append( text, textLength );
	out.reset( message );
	return NULL;
}

static int Answer( lua_State *L_, const char *pWhy )
{
	lua_pushboolean( L_, !pWhy );
	if ( !pWhy )
		return 1;
	lua_pushstring( L_, pWhy );
	return 2;
}

static int sbnet_Receive( lua_State *L_ )
{
	size_t length;
	const char *name = luaL_checklstring( L_, 1, &length );
	luaL_argcheck( L_, GoodName( name, length ), 1, "a name of 1 to 64 characters without spaces" );
	if ( !lua_isnoneornil( L_, 2 ) )
		luaL_checktype( L_, 2, LUA_TFUNCTION );
	lua_settop( L_, 2 );
	PushReceivers( L_ );
	lua_pushvalue( L_, 1 );
	lua_pushvalue( L_, 2 );
	lua_rawset( L_, -3 );
	return 0;
}

#ifndef CLIENT_DLL
//===========================================================================//
// Server
//===========================================================================//
#define SB_NET_QUEUED_MESSAGES	256
#define SB_NET_QUEUED_BYTES		( 4 * 1024 * 1024 )
#define SB_NET_QUEUED_DATA		8
#define SB_NET_QUEUED_DATA_BYTES ( 48 * 1024 * 1024 )
#define SB_NET_UNFINISHED		4
#define SB_NET_TIMEOUT			15.0
// what one client may send: bytes and messages, each a bucket that refills
#define SB_NET_BYTES_BURST		( 768 * 1024 )
#define SB_NET_BYTES_RATE		( 96 * 1024 )
#define SB_NET_STARTS_BURST		60
#define SB_NET_STARTS_RATE		30

struct Peer
{
	Peer() { Reset(); }
	void Reset()
	{
		active = false;
		messages.clear();
		data.clear();
		incoming.clear();
		tokens = 0;
		bytes = SB_NET_BYTES_BURST;
		starts = SB_NET_STARTS_BURST;
		last = Plat_FloatTime();
	}

	bool active;			// its client is in the game
	Queue messages, data;
	Transfers incoming;
	double tokens;			// bytes that may go out now
	double bytes, starts;	// bytes and messages that may come in now
	double last;
};

static Peer s_Peers[ MAX_PLAYERS + 1 ];
static std::map< int, std::shared_ptr< const std::string > > s_Blobs;
static int s_nBlob;

static bool Human( int i )
{
	CBasePlayer *pPlayer = i >= 1 && i <= gpGlobals->maxClients ? UTIL_PlayerByIndex( i ) : NULL;
	return pPlayer && pPlayer->IsConnected() && !pPlayer->IsFakeClient();
}

void SB_NetPlayerActive( int player )
{
	if ( player >= 1 && player <= MAX_PLAYERS )
		s_Peers[ player ].active = true;
}

void SB_NetPlayerGone( int player )
{
	if ( player >= 1 && player <= MAX_PLAYERS )
		s_Peers[ player ].Reset();
}

static void Refill( Peer &peer, double now )
{
	double passed = clamp( now - peer.last, 0.0, 10.0 );
	peer.last = now;
	peer.bytes = MIN( peer.bytes + passed * SB_NET_BYTES_RATE, (double)SB_NET_BYTES_BURST );
	peer.starts = MIN( peer.starts + passed * SB_NET_STARTS_RATE, (double)SB_NET_STARTS_BURST );
	peer.tokens = MIN( peer.tokens + passed * SB_NET_DOWN_RATE, 8192.0 );
}

static int FromBase64( char c )
{
	const char *p = c ? strchr( s_Base64, c ) : NULL;
	return p ? (int)( p - s_Base64 ) : -1;
}

void SB_NetClientData( int player, const char *pData )
{
	if ( !Human( player ) || !pData )
		return;
	Peer &peer = s_Peers[ player ];
	Refill( peer, Plat_FloatTime() );

	unsigned char packet[ SB_NET_HEADER + SB_NET_UP_CHUNK + 3 ];
	size_t length = 0, chars = strlen( pData );
	if ( chars > ( SB_NET_HEADER + SB_NET_UP_CHUNK + 2 ) / 3 * 4 )
		return Refused( "a chunk that is too large", player );
	// every chunk costs, whether it is kept or not
	if ( peer.bytes < chars * 3 / 4 )
	{
		peer.incoming.clear();
		return Refused( "too much at once", player );
	}
	peer.bytes -= chars * 3 / 4;
	unsigned int bits = 0;
	int count = 0;
	for ( size_t i = 0; i < chars && pData[i] != '='; i++ )
	{
		int value = FromBase64( pData[i] );
		if ( value < 0 )
			return Refused( "a broken chunk", player );
		bits = ( bits << 6 ) | value;
		count += 6;
		if ( count >= 8 && length < sizeof( packet ) )
		{
			count -= 8;
			packet[ length++ ] = (unsigned char)( bits >> count );
		}
	}
	if ( length <= SB_NET_HEADER )
		return Refused( "a broken chunk", player );

	int kind = packet[0];
	unsigned int id = Get( packet + 1, 2 ), total = Get( packet + 3, 4 ), offset = Get( packet + 7, 4 );
	// clients only send messages
	if ( kind != KIND_MESSAGE || total < 2 || total > SB_NET_MAX_MESSAGE || offset >= total )
		return Refused( "a size or kind that is not allowed", player );
	unsigned int key = ( kind << 16 ) | id;
	if ( offset == 0 )
	{
		if ( peer.starts < 1 )
			return Refused( "too many messages", player );
		peer.starts -= 1;
		peer.incoming.erase( key );
	}
	std::string message;
	if ( Assemble( peer.incoming, key, total, offset, packet + SB_NET_HEADER, length - SB_NET_HEADER,
				   SB_NET_UNFINISHED, player, message ) )
		Deliver( player, message );
}

static void SendChunk( int player, const std::string &packet )
{
	CSingleUserRecipientFilter filter( UTIL_PlayerByIndex( player ) );
	filter.MakeReliable();
	UserMessageBegin( filter, "SBNet" );
	for ( size_t i = 0; i < packet.size(); i++ )
		WRITE_BYTE( (unsigned char)packet[i] );
	MessageEnd();
}

static void Pump()
{
	double now = Plat_FloatTime();
	std::string packet;
	for ( int i = 1; i <= gpGlobals->maxClients; i++ )
	{
		Peer &peer = s_Peers[i];
		Refill( peer, now );
		Expire( peer.incoming, SB_NET_TIMEOUT );
		if ( !peer.active || !Human( i ) )
			continue;
		while ( peer.tokens > 0 && ( !peer.messages.empty() || !peer.data.empty() ) )
		{
			// messages before the module's bytes, which are large
			Queue &queue = !peer.messages.empty() ? peer.messages : peer.data;
			Outgoing &out = queue.front();
			int buffered = Buffered( engine->GetPlayerNetInfo( i ) );
			if ( buffered < 0 || buffered + SB_NET_DOWN_CHUNK + 32 > SB_NET_DOWN_ROOM )
				break;
			unsigned int chunk = MIN( (unsigned int)SB_NET_DOWN_CHUNK, (unsigned int)out.data->size() - out.sent );
			MakeChunk( out, chunk, packet );
			SendChunk( i, packet );
			peer.tokens -= packet.size() + 4;
			out.sent += chunk;
			if ( out.sent >= out.data->size() )
				queue.pop_front();
		}
	}
}

static const char *QueueMessage( int player, const std::shared_ptr< const std::string > &message )
{
	Peer &peer = s_Peers[ player ];
	if ( peer.messages.size() >= SB_NET_QUEUED_MESSAGES || Waiting( peer.messages ) + message->size() > SB_NET_QUEUED_BYTES )
		return "too much is waiting to be sent";
	Outgoing out = { message, 0, ++s_nTransfer, KIND_MESSAGE, 0 };
	peer.messages.push_back( out );
	return NULL;
}

int SB_NetBlobCreate( const void *data, unsigned int size )
{
	if ( !size || size > SB_NET_MAX_DATA )
		return 0;
	s_Blobs[ ++s_nBlob ].reset( new std::string( (const char *)data, size ) );
	return s_nBlob;
}

bool SB_NetBlobQueue( int blob, int player )
{
	if ( !s_Blobs.count( blob ) || !Human( player ) )
		return false;
	Peer &peer = s_Peers[ player ];
	const std::shared_ptr< const std::string > &data = s_Blobs[ blob ];
	if ( peer.data.size() >= SB_NET_QUEUED_DATA || Waiting( peer.data ) + data->size() > SB_NET_QUEUED_DATA_BYTES )
		return false;
	Outgoing out = { data, 0, ++s_nTransfer, KIND_DATA, blob };
	peer.data.push_back( out );
	return true;
}

bool SB_NetBlobPending( int blob )
{
	return s_Blobs.count( blob ) && s_Blobs[ blob ].use_count() > 1;
}

void SB_NetBlobCancel( int blob, int player )
{
	if ( player < 1 || player > MAX_PLAYERS )
		return;
	Queue &queue = s_Peers[ player ].data;
	for ( size_t i = 0; i < queue.size(); )
	{
		if ( queue[i].blob != blob )
		{
			i++;
			continue;
		}
		if ( queue[i].sent && Human( player ) )
		{
			// the client has part of it
			std::string packet;
			Put( packet, queue[i].kind | KIND_ABORT, 1 );
			Put( packet, queue[i].id, 2 );
			Put( packet, 0, 4 );
			Put( packet, 0, 4 );
			SendChunk( player, packet );
		}
		queue.erase( queue.begin() + i );
	}
}

void SB_NetBlobRelease( int blob )
{
	s_Blobs.erase( blob );
}

// sbnet.Send( player or nil for everyone, name, text )
static int sbnet_Send( lua_State *L_ )
{
	int player = 0;
	if ( !lua_isnil( L_, 1 ) )
	{
		CBasePlayer *pPlayer = ToBasePlayer( luaL_checkentity( L_, 1 ) );
		luaL_argcheck( L_, pPlayer != NULL, 1, "a player or nil" );
		player = pPlayer->entindex();
	}
	std::shared_ptr< const std::string > message;
	const char *pWhy = ReadMessage( L_, 2, message );
	if ( !pWhy && player )
		pWhy = Human( player ) ? QueueMessage( player, message ) : "that player has no client";
	else if ( !pWhy )
	{
		for ( int i = 1; i <= gpGlobals->maxClients; i++ )
		{
			if ( Human( i ) )
			{
				const char *pRefused = QueueMessage( i, message );
				if ( pRefused )
					pWhy = pRefused;
			}
		}
	}
	return Answer( L_, pWhy );
}

static const luaL_Reg sbnetlib[] = {
	{ "Send", sbnet_Send },
	{ "Receive", sbnet_Receive },
	{ NULL, NULL }
};

class CSBNetSystem : public CAutoGameSystemPerFrame
{
public:
	CSBNetSystem() : CAutoGameSystemPerFrame( "CSBNetSystem" ) {}
	virtual void FrameUpdatePostEntityThink() { Pump(); }
	// after the entities, whose OnRemove may still send
	virtual void LevelShutdownPostEntity() { Clear(); }
private:
	void Clear()
	{
		for ( int i = 0; i <= MAX_PLAYERS; i++ )
			s_Peers[i].Reset();
	}
};
static CSBNetSystem s_SBNetSystem;

#else // CLIENT_DLL
//===========================================================================//
// Client
//===========================================================================//
#define SB_NET_QUEUED_MESSAGES	64
#define SB_NET_QUEUED_BYTES		( 1024 * 1024 )
#define SB_NET_TIMEOUT			30.0
// below what the server accepts, so honest scripts are never refused
#define SB_NET_BYTES_BURST		( 256 * 1024 )
#define SB_NET_BYTES_RATE		( 64 * 1024 )
#define SB_NET_STARTS_BURST		40
#define SB_NET_STARTS_RATE		20

static Queue s_Queue;
static Transfers s_Incoming;
static double s_flBytes = SB_NET_BYTES_BURST, s_flStarts = SB_NET_STARTS_BURST, s_flLast;

static void SendPacket( const std::string &packet )
{
	std::string text;
	unsigned int bits = 0;
	int count = 0;
	for ( size_t i = 0; i < packet.size(); i++ )
	{
		bits = ( bits << 8 ) | (unsigned char)packet[i];
		for ( count += 8; count >= 6; )
		{
			count -= 6;
			text += s_Base64[ ( bits >> count ) & 63 ];
		}
	}
	if ( count )
		text += s_Base64[ ( bits << ( 6 - count ) ) & 63 ];
	while ( text.size() % 4 )
		text += '=';
	KeyValues *kv = new KeyValues( "sbnet" );
	kv->SetString( "d", text.c_str() );
	// the engine deletes it
	engine->ServerCmdKeyValues( kv );
}

static void Pump()
{
	double now = Plat_FloatTime();
	double passed = clamp( now - s_flLast, 0.0, 10.0 );
	s_flLast = now;
	s_flBytes = MIN( s_flBytes + passed * SB_NET_BYTES_RATE, (double)SB_NET_BYTES_BURST );
	s_flStarts = MIN( s_flStarts + passed * SB_NET_STARTS_RATE, (double)SB_NET_STARTS_BURST );
	Expire( s_Incoming, SB_NET_TIMEOUT );
	if ( !engine->IsInGame() )
		return;

	std::string packet;
	// a few a frame: the reliable stream has its limits
	for ( int n = 0; n < 4 && !s_Queue.empty() && s_flBytes > 0; n++ )
	{
		Outgoing &out = s_Queue.front();
		unsigned int chunk = MIN( (unsigned int)SB_NET_UP_CHUNK, (unsigned int)out.data->size() - out.sent );
		// its size as base64 in a KeyValues message
		int buffered = Buffered( engine->GetNetChannelInfo() );
		if ( buffered < 0 || buffered + (int)( SB_NET_HEADER + chunk ) * 4 / 3 + 48 > SB_NET_UP_ROOM )
			return;
		if ( out.sent == 0 )
		{
			if ( s_flStarts < 1 )
				return;
			s_flStarts -= 1;
		}
		MakeChunk( out, chunk, packet );
		SendPacket( packet );
		s_flBytes -= packet.size();
		out.sent += chunk;
		if ( out.sent >= out.data->size() )
			s_Queue.pop_front();
	}
}

static void MsgFunc_SBNet( bf_read &msg )
{
	unsigned char packet[256];
	int length = 0;
	while ( msg.GetNumBytesLeft() > 0 && length < (int)sizeof( packet ) )
		packet[ length++ ] = (unsigned char)msg.ReadByte();
	if ( length < SB_NET_HEADER )
		return Refused( "a broken chunk", 0 );

	int kind = packet[0];
	unsigned int id = Get( packet + 1, 2 ), total = Get( packet + 3, 4 ), offset = Get( packet + 7, 4 );
	if ( kind & KIND_ABORT )
	{
		s_Incoming.erase( ( ( kind & ~KIND_ABORT ) << 16 ) | id );
		return;
	}
	unsigned int most = kind == KIND_MESSAGE ? SB_NET_MAX_MESSAGE : SB_NET_MAX_DATA;
	if ( ( kind != KIND_MESSAGE && kind != KIND_DATA ) || !total || total > most || offset >= total )
		return Refused( "a size or kind that is not allowed", 0 );
	// bytes for the module: not kept when it is absent or does not want them
	if ( kind == KIND_DATA && offset == 0 && !SB_ExtrasWantsData( total ) )
		return;
	std::string whole;
	unsigned int key = ( kind << 16 ) | id;
	if ( offset == 0 )
		s_Incoming.erase( key );
	if ( !Assemble( s_Incoming, key, total, offset, packet + SB_NET_HEADER, length - SB_NET_HEADER,
					kind == KIND_MESSAGE ? 4 : 2, 0, whole ) )
		return;
	if ( kind == KIND_MESSAGE )
		Deliver( 0, whole );
	else
		SB_ExtrasData( whole.data(), (unsigned int)whole.size() );
}

// sbnet.SendToServer( name, text )
static int sbnet_SendToServer( lua_State *L_ )
{
	std::shared_ptr< const std::string > message;
	const char *pWhy = ReadMessage( L_, 1, message );
	if ( !pWhy && !engine->IsConnected() )
		pWhy = "not on a server";
	else if ( !pWhy && ( s_Queue.size() >= SB_NET_QUEUED_MESSAGES || Waiting( s_Queue ) + message->size() > SB_NET_QUEUED_BYTES ) )
		pWhy = "too much is waiting to be sent";
	else if ( !pWhy )
	{
		Outgoing out = { message, 0, ++s_nTransfer, KIND_MESSAGE, 0 };
		s_Queue.push_back( out );
	}
	return Answer( L_, pWhy );
}

static const luaL_Reg sbnetlib[] = {
	{ "SendToServer", sbnet_SendToServer },
	{ "Receive", sbnet_Receive },
	{ NULL, NULL }
};

// For testing that the server refuses what a changed client could send, needs
// sv_cheats: sbnet_forge <kind> <id> <total> <offset> <name> <textbytes>
CON_COMMAND_F( sbnet_forge, "Sends a made up sbnet chunk.", FCVAR_CHEAT | FCVAR_DONTRECORD )
{
	if ( args.ArgC() < 7 || !engine->IsInGame() )
		return;
	std::string packet;
	Put( packet, atoi( args[1] ), 1 );
	Put( packet, atoi( args[2] ), 2 );
	Put( packet, (unsigned int)strtoul( args[3], NULL, 10 ), 4 );
	Put( packet, (unsigned int)strtoul( args[4], NULL, 10 ), 4 );
	if ( atoi( args[4] ) == 0 )
	{
		Put( packet, (unsigned int)strlen( args[5] ), 1 );
		packet += args[5];
	}
	packet.append( clamp( atoi( args[6] ), 0, SB_NET_UP_CHUNK - 100 ), 'x' );
	SendPacket( packet );
}

class CSBNetSystem : public CAutoGameSystemPerFrame
{
public:
	CSBNetSystem() : CAutoGameSystemPerFrame( "CSBNetSystem" ), m_bHooked( false ) {}
	virtual void LevelInitPreEntity()
	{
		if ( !m_bHooked )
		{
			usermessages->HookMessage( "SBNet", MsgFunc_SBNet );
			m_bHooked = true;
		}
	}
	virtual void Update( float frametime ) { Pump(); }
	virtual void LevelShutdownPostEntity()
	{
		s_Queue.clear();
		s_Incoming.clear();
	}
private:
	bool m_bHooked;
};
static CSBNetSystem s_SBNetSystem;
#endif // CLIENT_DLL

LUALIB_API int luaopen_sbnet( lua_State *L_ )
{
	luaL_register( L_, "sbnet", sbnetlib );
	return 1;
}
