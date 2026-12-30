-- Garry's Job (server): timers, saved files, the bridge and console commands.

require( "hook" )
require( "concommand" )

GJ = GJ or {}

local DATA = "data/garrys_job"

function GJ.Log( text )
  dbg.Msg( "[garrys_job] " .. tostring( text ) .. "\n" )
end

function GJ.Safe( fn, ... )
  local ok, err = pcall( fn, ... )
  if ( not ok ) then dbg.Warning( "[garrys_job] " .. tostring( err ) .. "\n" ) end
  return ok
end

-- timers --------------------------------------------------------------------

local queue = {}

function GJ.After( seconds, fn )
  queue[ #queue + 1 ] = { at = gpGlobals.curtime() + seconds, fn = fn }
end

local function runTimers()
  if ( #queue == 0 ) then return end
  local now = gpGlobals.curtime()
  local due, later = {}, {}
  for _, job in ipairs( queue ) do
    if ( job.at <= now ) then due[ #due + 1 ] = job else later[ #later + 1 ] = job end
  end
  queue = later
  for _, job in ipairs( due ) do GJ.Safe( job.fn ) end
end

-- the host ------------------------------------------------------------------

function GJ.IsHost( ply )
  return SB ~= nil and IsValid( ply ) and SB.IsHost( ply )
end

function GJ.Host()
  local ply = UTIL.PlayerByIndex( 1 )
  if ( IsValid( ply ) and GJ.IsHost( ply ) ) then return ply end
  return nil
end

-- chat lines to the host, cut into pieces a user message can hold.  PENDING-LUA.md #3
function GJ.Tell( text )
  local ply = GJ.Host()
  text = tostring( text ):gsub( "[\r\n]+", " " ):gsub( "^#", " " )
  if ( not ply ) then GJ.Log( text ) return end
  local parts = 0
  while ( #text > 0 and parts < 6 ) do
    local cut = math.min( #text, 200 )
    -- not inside a UTF-8 character
    while ( cut > 1 and cut < #text and text:byte( cut + 1 ) >= 128 and text:byte( cut + 1 ) < 192 ) do cut = cut - 1 end
    UTIL.ClientPrint( ply, 3, text:sub( 1, cut ) )
    text = text:sub( cut + 1 )
    parts = parts + 1
  end
end

-- files ---------------------------------------------------------------------

function GJ.ReadFile( path, limit )
  if ( not filesystem.FileExists( path, "MOD" ) ) then return nil end
  local size = filesystem.Size( path, "MOD" )
  if ( size > ( limit or 1024 * 1024 ) ) then return nil end
  local ok, text = pcall( function()
    local file = filesystem.Open( path, "rb", "MOD" )
    local _, data = filesystem.Read( size, file )
    filesystem.Close( file )
    return data
  end )
  if ( ok ) then return text end
  GJ.Log( "could not read " .. path )
  return nil
end

local function writeFile( name, text )
  local ok, err = pcall( function()
    filesystem.CreateDirHierarchy( DATA, "MOD" )
    local file = filesystem.Open( DATA .. "/" .. name, "wb", "MOD" )
    filesystem.Write( text, file )
    filesystem.Close( file )
  end )
  if ( not ok ) then GJ.Log( "could not write " .. name .. ": " .. tostring( err ) ) end
end

-- cut to a number of bytes, without splitting a UTF-8 character
function GJ.Cut( text, limit )
  text = tostring( text or "" )
  if ( #text <= limit ) then return text end
  while ( limit > 0 and text:byte( limit + 1 ) >= 128 and text:byte( limit + 1 ) < 192 ) do limit = limit - 1 end
  return text:sub( 1, limit )
end

GJ.data = { desc = "", resume = "", code = "", link = "", provider = "openai", history = {} }

local dirty = {}
local saveat

function GJ.Load()
  local data, limits = GJ.data, GJ_CONFIG.limits
  data.desc = GJ.Cut( GJ.ReadFile( DATA .. "/desc.md" ) or "", limits.document )
  data.resume = GJ.Cut( GJ.ReadFile( DATA .. "/resume.md" ) or "", limits.document )
  data.code = GJ.Cut( GJ.ReadFile( DATA .. "/code.txt" ) or "", limits.code )
  local history = util.JSONToTable( GJ.ReadFile( DATA .. "/history.json", 4 * 1024 * 1024 ) or "" )
  data.history = type( history ) == "table" and history or {}
  local settings = util.JSONToTable( GJ.ReadFile( DATA .. "/settings.json" ) or "" )
  data.provider = GJ_CONFIG.llm.provider
  if ( type( settings ) == "table" ) then
    if ( GJ_CONFIG.llm.providers[ settings.provider ] ) then data.provider = settings.provider end
    if ( type( settings.link ) == "string" ) then data.link = settings.link end
  end
end

function GJ.Save()
  saveat = nil
  local data = GJ.data
  if ( dirty.desc ) then writeFile( "desc.md", data.desc ) end
  if ( dirty.resume ) then writeFile( "resume.md", data.resume ) end
  if ( dirty.code ) then writeFile( "code.txt", data.code ) end
  if ( dirty.history ) then writeFile( "history.json", util.TableToJSON( data.history, true ) or "[]" ) end
  if ( dirty.settings ) then
    writeFile( "settings.json", util.TableToJSON( { provider = data.provider, link = data.link }, true ) or "{}" )
  end
  dirty = {}
end

-- what: "desc", "resume", "code", "history" or "settings"
function GJ.Changed( what )
  dirty[ what ] = true
  saveat = gpGlobals.curtime() + 2
  GJ.PublishData()
end

-- the bridge ----------------------------------------------------------------

-- done( ok, body, code ). ok means an answer with status 200.
function GJ.Bridge( method, path, body, done )
  local queued, why = HTTP{
    url = GJ_CONFIG.bridge.url .. path, method = method, body = body,
    type = "application/json",
    headers = { [ GJ_CONFIG.bridge.header ] = "1" }, timeout = 15,
    success = function( code, answer )
      if ( done ) then GJ.Safe( done, code == 200, answer, code ) end
    end,
    failed = function( reason )
      if ( done ) then GJ.Safe( done, false, reason, 0 ) end
    end,
  }
  if ( not queued and done ) then GJ.Safe( done, false, why, 0 ) end
end

-- There are no net messages: the menu reads two documents from the bridge,
-- "state" and "data".  PENDING-LUA.md #3
local publish = { state = false, data = false }
local sending = {}
local datarev = 0
local nextpublish = 0

function GJ.PublishState() publish.state = true end

function GJ.PublishData()
  publish.data = true
  publish.state = true
  datarev = datarev + 1
end

local function document( name )
  if ( name == "data" ) then
    local data = GJ.data
    -- the newest interviews, as many as fit
    local history, size = {}, #data.desc + #data.resume + #data.code
    for i = #data.history, 1, -1 do
      local e = data.history[ i ]
      size = size + #( e.desc or "" ) + #( e.resume or "" ) + #( e.feedback or "" ) + #( e.transcript or "" )
      if ( size > 180000 ) then break end
      table.insert( history, 1, e )
    end
    return { rev = datarev, desc = data.desc, resume = data.resume, code = data.code, link = data.link,
             provider = data.provider, history = history }
  end
  local state = GJ.InterviewState and GJ.InterviewState() or {}
  state.datarev = datarev
  return state
end

local function runPublish()
  local now = gpGlobals.curtime()
  if ( now < nextpublish ) then return end
  nextpublish = now + 0.5
  for name, wanted in pairs( publish ) do
    if ( wanted and not sending[ name ] ) then
      local body = util.TableToJSON( document( name ) )
      publish[ name ] = false
      if ( body ) then
        sending[ name ] = true
        GJ.Bridge( "PUT", "/doc/" .. name, body, function()
          sending[ name ] = false
        end )
      end
    end
  end
end

-- a model for a scripted entity ----------------------------------------------

function GJ.Precache( model )
  local base = _R.CBaseEntity
  local allowed = base.IsPrecacheAllowed()
  base.SetAllowPrecache( true )
  base.PrecacheModel( model )
  base.SetAllowPrecache( allowed )
end

function GJ.SetupProp( ent, models, solid )
  local model
  for _, candidate in ipairs( models ) do
    if ( filesystem.FileExists( candidate, "GAME" ) ) then model = candidate break end
  end
  if ( not model ) then GJ.Log( "no model for " .. ent:GetClassname() ) return end
  GJ.Precache( model )
  ent:SetModel( model )
  ent:VPhysicsInitNormal( solid, 0, false )
  local phys = ent:VPhysicsGetObject()
  if ( phys ) then phys:EnableMotion( false ) end
end

-- hooks ---------------------------------------------------------------------

hook.add( "Think", "garrys_job_core", function()
  GJ.Safe( runTimers )
  if ( saveat and gpGlobals.curtime() >= saveat ) then GJ.Safe( GJ.Save ) end
  GJ.Safe( runPublish )
end )

hook.add( "LevelShutdown", "garrys_job_core", function()
  if ( GJ.Shutdown ) then GJ.Safe( GJ.Shutdown ) end
  GJ.Safe( GJ.Save )
end )

-- requests from the menu -----------------------------------------------------

local documents = { desc = true, resume = true, code = true, link = true, say = true }

-- the client put a long text in the bridge: fetch it.  PENDING-LUA.md #3
local function pull( what )
  GJ.Bridge( "GET", "/doc/c_" .. what, nil, function( ok, text )
    if ( not ok ) then GJ.Tell( "Garry's Job: could not get the text from the bridge" ) return end
    local data, limits = GJ.data, GJ_CONFIG.limits
    if ( what == "say" ) then
      GJ.Answer( GJ.Cut( text, 2000 ) )
    elseif ( what == "link" ) then
      data.link = GJ.Cut( text:gsub( "%s", "" ), 2000 )
      GJ.Changed( "settings" )
      GJ.FetchDetails( data.link )
    elseif ( what == "code" ) then
      data.code = GJ.Cut( text, limits.code )
      GJ.Changed( "code" )
    else
      data[ what ] = GJ.Cut( text, limits.document )
      GJ.Changed( what )
    end
  end )
end

local controls = {
  start = function() GJ.Start() end,
  stop = function() GJ.Stop() end,
  restart = function() GJ.Restart() end,
  pause = function() GJ.Pause() end,
}

local function action( ply, args )
  if ( not GJ.IsHost( ply ) ) then return false, "only the host can use Garry's Job" end
  local cmd, arg = args[ 1 ], args[ 2 ]
  if ( controls[ cmd ] ) then
    controls[ cmd ]()
  elseif ( cmd == "push" and documents[ arg ] ) then
    pull( arg )
  elseif ( cmd == "submit" ) then
    GJ.SubmitCode()
  elseif ( cmd == "provider" and GJ_CONFIG.llm.providers[ arg ] ) then
    GJ.data.provider = arg
    GJ.Changed( "settings" )
  elseif ( cmd == "hello" ) then
    GJ.PublishData()
  else
    return false, "bad request"
  end
  return true
end

hook.add( "Initialize", "garrys_job_core", function()
  if ( not SB or not SB.AddAction ) then return end      -- another gamemode
  GJ.Safe( GJ.Load )
  SB.AddAction( "gj", action )
  GJ.PublishData()
end )

-- console -------------------------------------------------------------------

local function command( name, fn, help )
  concommand.Create( name, function( ply, cmd, argstring )
    if ( not GJ.IsHost( ply ) ) then return end
    GJ.Safe( fn, ply, tostring( argstring or "" ) )
  end, help, 0 )
end

command( "gj_start", function() GJ.Start() end, "Garry's Job: start the interview" )
command( "gj_stop", function() GJ.Stop() end, "Garry's Job: end and grade the interview" )
command( "gj_restart", function() GJ.Restart() end, "Garry's Job: throw the interview away and start again" )
command( "gj_pause", function() GJ.Pause() end, "Garry's Job: pause or go on" )
command( "gj_reload", function() GJ.Load() GJ.PublishData() end, "Garry's Job: read the saved files again" )
command( "gj_do", function( ply, arg ) GJ.NPCDoAll( arg ) end, "Garry's Job: gj_do <gesture|emotion|take_seat|stand_up>" )
command( "gj_play", function( ply, arg ) GJ.PlayTest( arg ) end,
         "Garry's Job: gj_play <url or sound file below sound/> on the first interviewer" )
