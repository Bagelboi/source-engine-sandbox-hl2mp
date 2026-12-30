-- The server end of engine.RequestSandbox: the console command "hl2sb_menu".
-- Everything in it comes from the client and is checked here. Class names and
-- model paths never come from the client, only ids into SBLists.

require( "concommand" )

SB = SB or {}
SB.Actions = {}

local DELAY = 0.15   -- between two requests that create something
local nextrequest = {}
SB.NextRequest = nextrequest

local function reply( ply, message )
  if ( message and IsValid( ply ) ) then UTIL.ClientPrint( ply, 4, message ) end
end

-- action: fn( ply, args ) -> ok, message. limited: rate limited.
function SB.AddAction( name, fn, limited )
  SB.Actions[ name ] = { fn = fn, limited = limited }
end

-- argstring as typed after "hl2sb_menu". Returns ok, message.
function SB.Request( ply, argstring )
  if ( not IsValid( ply ) or not ply:IsPlayer() ) then return false, "no player" end
  if ( not ply:IsAlive() ) then return false, "you are dead" end
  local args = {}
  for word in tostring( argstring ):gmatch( "%S+" ) do
    if ( #args >= 8 or #word > 32 or not word:match( "^[%w_%.%-]+$" ) ) then return false, "bad request" end
    args[ #args + 1 ] = word
  end
  local action = SB.Actions[ table.remove( args, 1 ) or "" ]
  if ( not action ) then return false, "unknown action" end
  if ( action.limited ) then
    local i, now = ply:entindex(), gpGlobals.curtime()
    -- curtime starts again with a new map
    if ( nextrequest[ i ] and now < nextrequest[ i ] and nextrequest[ i ] - now < 2 * DELAY ) then return false, "too fast" end
    nextrequest[ i ] = now + DELAY
  end
  return action.fn( ply, args )
end

local function command( ply, cmd, argstring )
  local ok, message = SB.Request( ply, argstring )
  reply( ply, message )
end
concommand.Create( "hl2sb_menu", command, "Sandbox menu request" )

local function undo( ply )
  if ( IsValid( ply ) ) then reply( ply, select( 2, SB.Request( ply, "undo" ) ) ) end
end
concommand.Create( "undo", undo, "Undo the last thing you made" )
concommand.Create( "gm_undo", undo, "Undo the last thing you made" )

SB.AddAction( "undo", function( ply ) return SB.Undo( ply ) end )
SB.AddAction( "removeall", function( ply ) return SB.Cleanup( ply ) end )
-- NPCs stop thinking, for everyone: the host only. "1" or "0"
SB.AddAction( "ai", function( ply, args )
  if ( not SB.IsHost( ply ) ) then return false, "only the host can turn NPC AI off" end
  if ( args[ 1 ] ~= "0" and args[ 1 ] ~= "1" ) then return false, "bad request" end
  cvar.FindVar( "sb_ai_disabled" ):SetValue( tonumber( args[ 1 ] ) )
  return true, args[ 1 ] == "1" and "NPC AI off" or "NPC AI on"
end, true )

-- everyone's: the player hosting the game only
SB.AddAction( "cleanup", function( ply )
  if ( not SB.IsHost( ply ) ) then return false, "only the host can clean up everything" end
  return SB.Cleanup()
end )
-- and what no record lists: NPCs, corpses, props, dropped weapons, gibs, decals.
-- Players, what they carry and the map's own things stay.
SB.AddAction( "removeeverything", function( ply )
  if ( not SB.IsHost( ply ) ) then return false, "only the host can remove everything" end
  SB.Cleanup()
  return true, sbox.RemoveClutter() .. " more removed"
end )

-- the same from the console of a dedicated server, which has no menu
concommand.Create( "hl2sb_removeeverything", function( ply )
  if ( IsValid( ply ) and not SB.IsHost( ply ) ) then return end
  SB.Cleanup()
  print( sbox.RemoveClutter() .. " more removed" )
end, "Remove everything the players made, corpses and debris (host or server console)" )
