-- Garry's Job (server): voices and lip sync. A line is spoken by Windows
-- (sbtts; eSpeak NG on Linux), by DeepInfra or ElevenLabs (HTTP), or by the optional bridge (Kitten,
-- Piper, eSpeak). The bytes are played with sbaudio.PlayData and measured with
-- sbaudio.Envelope, all of the sb_extras module; without it the line is only
-- read. A voice that fails is replaced by the Windows one.

require( "hook" )

GJ = GJ or {}

-- what the module sends a client in a second, for when a sound will be heard
local SEND_RATE = 128 * 1024

local queue = {}            -- lines waiting
local current               -- the line being made or heard
local said                  -- the voice that was last announced
local windows               -- names of the installed voices

local function available()
  return sbaudio ~= nil and sbaudio.PlayData ~= nil and sbtts ~= nil
end

-- the setting is called "windows" on Linux too, where eSpeak NG is what speaks
local linux = package.config:sub( 1, 1 ) == "/"
local names = { windows = linux and "eSpeak NG voices (built in)" or "Windows voices", deepinfra = "DeepInfra speech (paid)",
                elevenlabs = "ElevenLabs speech (paid)", kitten = "Kitten TTS (bridge)", piper = "Piper (bridge)", espeak = "eSpeak NG (bridge)" }

-- which voice is heard, said in the chat when it changes
local function using( backend, why )
  local text = names[ backend ] or backend
  if ( why ) then text = text .. ", because " .. tostring( why ):sub( 1, 200 ) end
  if ( text == said ) then return end
  said = text
  GJ.Tell( "Garry's Job voice: " .. text )
  GJ.PublishState()
end

function GJ.VoiceStatus()
  if ( not available() ) then return "none (sb_extras is not installed)" end
  return said or names[ GJ.data.voice ] or GJ.data.voice
end

function GJ.VoiceReset()
  said = nil
  GJ.voicewarned = false
  GJ.PublishState()
end

-- how open the mouth is now, 0 to 1; nil before and after the sound
function GJ.MouthLevel( npc )
  local talk = npc.talk
  if ( not talk ) then return nil end
  local time = gpGlobals.curtime() - talk.start
  if ( time < 0 or time > talk.length ) then return nil end
  local level
  if ( talk.levels ) then
    level = talk.levels[ math.floor( time * GJ_CONFIG.npc.mouth.steps ) + 1 ] or 0
  else
    -- no voice: just look like talking
    level = math.abs( math.sin( time * 9 ) ) * ( 0.45 + 0.3 * math.sin( time * 2.3 ) )
  end
  return math.min( level * GJ_CONFIG.npc.mouth.gain, 1 )
end

local function estimate( text )
  local words = 0
  for _ in text:gmatch( "%S+" ) do words = words + 1 end
  return math.min( math.max( words * 0.38, 1.5 ), 40 )
end

local function alive( line )
  return current == line and IsValid( line.npc.body )
end

local function begin( line, delay, levels, length )
  -- shown when it is first heard, not again after a pause
  if ( line.onstart ) then
    GJ.Safe( line.onstart )
    line.onstart = nil
  end
  line.npc.talk = { start = gpGlobals.curtime() + delay, levels = levels, length = length }
  line.ends = gpGlobals.curtime() + delay + length + 0.4
end

-- no voice: the line is only read
local function textOnly( line, why )
  if ( not alive( line ) ) then return end
  if ( why and not GJ.voicewarned ) then
    GJ.voicewarned = true
    GJ.Tell( "Garry's Job: no voice (" .. tostring( why ):sub( 1, 300 ) .. "). The interview goes on as text." )
  end
  begin( line, 0, nil, estimate( line.text ) )
end

-- plays WAV or OGG bytes on the figure and gives the mouth their loudness
local function playBytes( npc, data )
  local levels, seconds = sbaudio.Envelope( data, GJ_CONFIG.npc.mouth.steps )
  if ( not levels ) then return nil, seconds end
  local id, why = sbaudio.PlayData{ data = data, entity = npc.body, delay = 0 }
  if ( not id ) then return nil, why end
  return id, levels, seconds, #data / SEND_RATE + 0.15
end

local function speakWindows( line, why )
  if ( not alive( line ) ) then return end
  if ( not windows or #windows == 0 ) then windows = sbtts.Voices() end
  local rates = GJ_CONFIG.voice.windows.rates
  local voice = #windows > 0 and windows[ ( line.npc.voice - 1 ) % #windows + 1 ] or nil
  local queued, id = sbtts.Speak{
    text = GJ.Cut( line.text, 1000 ), voice = voice, rate = rates[ ( line.npc.voice - 1 ) % #rates + 1 ] or 0,
    entity = line.npc.body, steps = GJ_CONFIG.npc.mouth.steps,
    done = function( seconds, levels )
      if ( not alive( line ) ) then return end
      if ( not seconds ) then textOnly( line, levels ) return end
      begin( line, 0.1, levels, seconds )
    end }
  if ( not queued ) then textOnly( line, id ) return end
  line.sound = id
  using( "windows", why )
end

-- another voice failed: Windows speaks instead
local function fallBack( line, why )
  if ( not alive( line ) ) then return end
  speakWindows( line, tostring( why ) )
end

local function playLine( line, backend, data )
  if ( not alive( line ) ) then return end
  local id, levels, seconds, delay = playBytes( line.npc, data )
  if ( not id ) then fallBack( line, levels ) return end
  line.sound = id
  using( backend )
  begin( line, delay, levels, seconds )
end

local function speakCloud( line, backend )
  local cfg = GJ_CONFIG.voice[ backend ]
  local key = GJ.ApiKey( backend )
  if ( not key ) then fallBack( line, "there is no " .. backend .. " key in garrys_job_keys.cfg" ) return end
  local voice = cfg.voices[ ( line.npc.voice - 1 ) % #cfg.voices + 1 ]
  local url, request, headers = cfg.url, nil, nil
  if ( backend == "elevenlabs" ) then
    -- the voice is part of the address: nothing but an id goes there
    if ( type( voice ) ~= "string" or not voice:match( "^%w+$" ) ) then fallBack( line, "a bad voice id" ) return end
    url = cfg.url .. voice .. "?output_format=" .. cfg.format
    request = { model_id = cfg.model, text = GJ.Cut( line.text, 1400 ) }
    headers = { [ "xi-api-key" ] = key }
  else
    request = { model = cfg.model, input = GJ.Cut( line.text, 1400 ), response_format = "wav", voice = voice }
    headers = { [ "Authorization" ] = "Bearer " .. key }
  end
  local queued, why = HTTP{
    url = url, method = "POST", type = "application/json", body = util.TableToJSON( request ),
    headers = headers, timeout = 60,
    success = function( code, body )
      if ( code ~= 200 ) then fallBack( line, GJ.HttpWhy( code, body ) ) return end
      playLine( line, backend, body )
    end,
    failed = function( reason ) fallBack( line, GJ.Scrub( reason ) ) end }
  if ( not queued ) then fallBack( line, GJ.Scrub( why ) ) end
end

-- done( ok, body ). ok means an answer with status 200.
function GJ.Bridge( method, path, body, done )
  local queued, why = HTTP{
    url = GJ_CONFIG.bridge.url .. path, method = method, body = body,
    type = "application/json",
    headers = { [ GJ_CONFIG.bridge.header ] = "1" }, timeout = 15,
    success = function( code, answer ) GJ.Safe( done, code == 200, answer ) end,
    failed = function( reason ) GJ.Safe( done, false, reason ) end,
  }
  if ( not queued ) then GJ.Safe( done, false, why ) end
end

-- the bridge works on its own, so ask until it is done
local function poll( line, id, deadline )
  if ( not alive( line ) ) then return end
  GJ.Bridge( "GET", "/speech/" .. id, nil, function( ok, body )
    if ( not alive( line ) ) then return end
    local answer = ok and util.JSONToTable( body )
    if ( not answer ) then fallBack( line, ok and "a bad answer of the bridge" or body ) return end
    if ( answer.status == "pending" ) then
      -- a model loading for the first time may download itself
      if ( answer.loading and not line.loading ) then
        line.loading = true
        deadline = gpGlobals.curtime() + 320
        line.deadline = deadline + 30
        GJ.Tell( "Garry's Job: loading the voice model..." )
      end
      if ( gpGlobals.curtime() > deadline ) then fallBack( line, "the voice took too long" ) return end
      GJ.After( 0.3, function() poll( line, id, deadline ) end )
    elseif ( answer.status == "done" ) then
      GJ.Bridge( "GET", "/a/" .. id .. ".wav", nil, function( got, data )
        if ( not alive( line ) ) then return end
        if ( not got ) then fallBack( line, data ) return end
        -- the engine the bridge ended up with
        local engine = names[ answer.engine ] and answer.engine or GJ.data.voice
        playLine( line, engine, data )
      end )
    else
      fallBack( line, answer.error or "the bridge could not speak" )
    end
  end )
end

local function speakBridge( line, backend )
  local body = util.TableToJSON( { voice = line.npc.voice, engine = backend, text = GJ.Cut( line.text, 1400 ) } )
  GJ.Bridge( "POST", "/speech", body, function( ok, reply )
    if ( not alive( line ) ) then return end
    local answer = ok and util.JSONToTable( reply )
    if ( not answer or type( answer.id ) ~= "string" or not answer.id:match( "^%x+$" ) ) then
      fallBack( line, "the bridge is not running, or sb_http_allow_local is not 1" )
      return
    end
    poll( line, answer.id, gpGlobals.curtime() + 150 )
  end )
end

local function startLine( line )
  current = line
  if ( not available() ) then textOnly( line ) return end
  line.deadline = gpGlobals.curtime() + 100
  local backend = GJ.data.voice
  if ( backend == "deepinfra" or backend == "elevenlabs" ) then speakCloud( line, backend )
  elseif ( backend == "windows" ) then speakWindows( line )
  else speakBridge( line, backend ) end
end

-- queue a line. onstart and done are optional
function GJ.Say( npc, text, onstart, done )
  queue[ #queue + 1 ] = { npc = npc, text = text, onstart = onstart, done = done }
end

local function silence( line )
  line.npc.talk = nil
  -- also a voice that is still being made
  if ( line.sound ) then sbaudio.Stop( line.sound ) line.sound = nil end
end

function GJ.SpeechStop()
  if ( current ) then silence( current ) end
  current, queue = nil, {}
end

-- stop the line being said and keep it, to say it again later
function GJ.SpeechHold()
  if ( not current ) then return end
  silence( current )
  local line = current
  current = nil
  -- a new table, so that callbacks of the old one do nothing
  table.insert( queue, 1, { npc = line.npc, text = line.text, onstart = line.onstart, done = line.done } )
end

function GJ.Speaking() return current ~= nil or #queue > 0 end

function GJ.NPCRemoved( npc )
  for i = #queue, 1, -1 do
    if ( queue[ i ].npc == npc ) then table.remove( queue, i ) end
  end
  if ( current and current.npc == npc ) then
    silence( current )
    current = nil
  end
  if ( GJ.InterviewerRemoved ) then GJ.InterviewerRemoved( npc ) end
end

-- gj_play: any audio on the first interviewer
function GJ.PlayTest( source )
  local npc = GJ.NPCs[ 1 ]
  if ( not npc or not IsValid( npc.body ) ) then GJ.Tell( "spawn an interviewer first" ) return end
  if ( not available() ) then GJ.Tell( GJ.Missing() ) return end
  source = source:gsub( "^%s*\"?", "" ):gsub( "\"?%s*$", "" )
  if ( source == "" ) then GJ.Tell( "gj_play <url or sound file below sound/>" ) return end
  GJ.SpeechStop()
  local function start( levels, seconds, delay )
    npc.talk = { start = gpGlobals.curtime() + delay, levels = levels, length = seconds }
  end
  if ( source:match( "^https?://" ) ) then
    local queued, why = HTTP{ url = source, timeout = 30,
      success = function( code, data )
        if ( code ~= 200 or not IsValid( npc.body ) ) then GJ.Tell( "download failed: " .. code ) return end
        local id, levels, seconds, delay = playBytes( npc, data )
        if ( not id ) then GJ.Tell( tostring( levels ) ) return end
        start( levels, seconds, delay )
      end,
      failed = function( reason ) GJ.Tell( "download failed: " .. reason ) end }
    if ( not queued ) then GJ.Tell( "download failed: " .. tostring( why ) ) end
    return
  end
  local path = "sound/" .. source
  if ( source:find( "..", 1, true ) or not filesystem.FileExists( path, "GAME" ) ) then GJ.Tell( "no such sound" ) return end
  _R.CBaseEntity.PrecacheSound( source )
  local levels, seconds = sbaudio.Envelope( path, GJ_CONFIG.npc.mouth.steps )
  local length = npc.body:EmitSound( source )
  start( levels, levels and seconds or length or 3, 0 )
end

local function think()
  local now = gpGlobals.curtime()
  for _, npc in ipairs( GJ.NPCs ) do
    if ( npc.talk and now > npc.talk.start + npc.talk.length + 0.2 ) then npc.talk = nil end
  end

  if ( current and current.ends and now >= current.ends ) then
    local line = current
    current = nil
    line.npc.talk = nil
    if ( line.done ) then GJ.Safe( line.done ) end
  elseif ( current and not current.ends and current.deadline and now > current.deadline ) then
    textOnly( current, "the voice took too long" )
  end
  if ( not current and #queue > 0 and not ( GJ.Paused and GJ.Paused() ) ) then
    local line = table.remove( queue, 1 )
    if ( IsValid( line.npc.body ) ) then startLine( line ) end
  end
end

hook.add( "Think", "garrys_job_speech", function() GJ.Safe( think ) end )
