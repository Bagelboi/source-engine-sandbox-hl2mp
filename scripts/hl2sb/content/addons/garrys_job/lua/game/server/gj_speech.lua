-- Garry's Job (server): speech and lip sync. A line goes to the bridge, comes
-- back as a WAV, its loudness is measured here (nothing can ask a playing sound
-- how loud it is), then everyone hears it and the mouth follows.

require( "hook" )

GJ = GJ or {}

local SAMPLES = 48          -- looked at in each step of the loudness envelope
local STEPS_PER_TICK = 60
local START_DELAY = 0.6     -- time for the client to download the sound

local queue = {}            -- lines waiting
local current               -- the line being made or heard
local envelopes = {}        -- jobs measuring a WAV

local function u16( s, i )
  local a, b = s:byte( i, i + 1 )
  return a + b * 256
end

local function u32( s, i )
  local a, b, c, d = s:byte( i, i + 3 )
  return a + b * 256 + c * 65536 + d * 16777216
end

-- where the samples are: { pos, frames, block, bits, rate }, or nil and why.
-- PENDING-LUA.md #2
function GJ.ParseWav( s )
  if ( #s < 44 or s:sub( 1, 4 ) ~= "RIFF" or s:sub( 9, 12 ) ~= "WAVE" ) then return nil, "not a WAV" end
  local pos, fmt = 13, nil
  while ( pos + 7 <= #s ) do
    local id, size = s:sub( pos, pos + 3 ), u32( s, pos + 4 )
    local left = #s - pos - 7
    if ( id == "fmt " and size >= 16 and left >= 16 ) then
      fmt = { format = u16( s, pos + 8 ), channels = u16( s, pos + 10 ), rate = u32( s, pos + 12 ),
              bits = u16( s, pos + 22 ) }
    elseif ( id == "data" ) then
      if ( not fmt ) then return nil, "no format" end
      if ( fmt.format ~= 1 and fmt.format ~= 65534 ) then return nil, "not PCM" end
      if ( ( fmt.bits ~= 8 and fmt.bits ~= 16 ) or fmt.channels < 1 or fmt.channels > 2 or
           fmt.rate < 4000 or fmt.rate > 96000 ) then return nil, "format not supported" end
      -- streamed files leave the length 0 or all ones
      if ( size == 0 or size > left ) then size = left end
      local block = fmt.channels * fmt.bits / 8
      return { pos = pos + 8, frames = math.floor( size / block ), block = block, bits = fmt.bits, rate = fmt.rate }
    end
    pos = pos + 8 + size + size % 2
  end
  return nil, "no data"
end

-- measures a little each tick, then done( levels, seconds )
local function measure( data, done )
  local wav, why = GJ.ParseWav( data )
  if ( not wav or wav.frames == 0 ) then return false, why end
  local window = wav.rate / GJ_CONFIG.npc.mouth.steps
  envelopes[ #envelopes + 1 ] = { data = data, wav = wav, window = window,
    count = math.ceil( wav.frames / window ), levels = {}, peak = 0, at = 0, done = done }
  return true
end

local function measureStep( job )
  local data, wav = job.data, job.wav
  local last = math.min( job.at + STEPS_PER_TICK, job.count )
  for n = job.at, last - 1 do
    local first = math.floor( n * job.window )
    local frames = math.min( math.floor( job.window ), wav.frames - first )
    local stride = math.max( math.floor( frames / SAMPLES ), 1 )
    local sum, count = 0, 0
    for f = 0, frames - 1, stride do
      local i = wav.pos + ( first + f ) * wav.block
      local v
      if ( wav.bits == 16 ) then
        v = u16( data, i )
        if ( v >= 32768 ) then v = v - 65536 end
        v = v / 32768
      else
        v = ( data:byte( i ) - 128 ) / 128
      end
      sum, count = sum + v * v, count + 1
    end
    local level = count > 0 and math.sqrt( sum / count ) or 0
    job.levels[ n + 1 ] = level
    if ( level > job.peak ) then job.peak = level end
  end
  job.at = last
  if ( job.at < job.count ) then return false end
  local scale = job.peak > 0.01 and 1 / job.peak or 0
  for i = 1, #job.levels do job.levels[ i ] = math.min( job.levels[ i ] * scale, 1 ) end
  job.done( job.levels, wav.frames / wav.rate )
  return true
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
    -- nothing to measure (OGG, or no voice): just look like talking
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
    GJ.Tell( "Garry's Job: no voice (" .. tostring( why ):sub( 1, 300 ) ..
             "). Is bridge/start_bridge.cmd running and sb_http_allow_local 1? The interview goes on as text." )
  end
  begin( line, 0, nil, estimate( line.text ) )
end

-- the sound system only takes a URL.  PENDING-LUA.md #1
local function playWav( line, path, data )
  local ok = measure( data, function( levels, seconds )
    if ( not alive( line ) ) then return end
    line.sound = sbaudio.Play{ url = GJ_CONFIG.bridge.url .. path, entity = line.npc.body, delay = START_DELAY }
    begin( line, START_DELAY, levels, seconds )
  end )
  if ( not ok ) then textOnly( line, "the bridge sent no usable WAV" ) end
end

-- the bridge works on its own, so ask until it is done.  PENDING-LUA.md #4
local function poll( line, id, deadline )
  if ( not alive( line ) ) then return end
  GJ.Bridge( "GET", "/speech/" .. id, nil, function( ok, body )
    if ( not alive( line ) ) then return end
    local answer = ok and util.JSONToTable( body )
    if ( not answer ) then textOnly( line, ok and "bad answer" or body ) return end
    -- which voice engine is used and why, said once
    if ( type( answer.note ) == "string" and answer.note ~= "" and answer.note ~= GJ.voicenote ) then
      GJ.voicenote = answer.note
      GJ.Tell( "Garry's Job voice: " .. answer.note )
    end
    if ( answer.status == "pending" ) then
      -- a model loading for the first time may download itself
      if ( answer.loading and not line.loading ) then
        line.loading = true
        deadline = gpGlobals.curtime() + 320
        GJ.Tell( "Garry's Job: loading the voice model..." )
      end
      if ( gpGlobals.curtime() > deadline ) then textOnly( line, "the voice took too long" ) return end
      GJ.After( 0.3, function() poll( line, id, deadline ) end )
    elseif ( answer.status == "done" ) then
      local path = "/a/" .. id .. ".wav"
      GJ.Bridge( "GET", path, nil, function( got, data )
        if ( not alive( line ) ) then return end
        if ( not got ) then textOnly( line, data ) return end
        GJ.voicewarned = false
        playWav( line, path, data )
      end )
    else
      textOnly( line, answer.error or "speech failed" )
    end
  end )
end

local function startLine( line )
  current = line
  local body = util.TableToJSON( { voice = line.npc.voice, text = GJ.Cut( line.text, 1400 ) } )
  GJ.Bridge( "POST", "/speech", body, function( ok, reply )
    if ( not alive( line ) ) then return end
    local answer = ok and util.JSONToTable( reply )
    if ( not answer or type( answer.id ) ~= "string" or not answer.id:match( "^%x+$" ) ) then
      textOnly( line, ok and "bad answer" or reply )
      return
    end
    poll( line, answer.id, gpGlobals.curtime() + 150 )
  end )
end

-- queue a line. onstart and done are optional
function GJ.Say( npc, text, onstart, done )
  queue[ #queue + 1 ] = { npc = npc, text = text, onstart = onstart, done = done }
end

local function silence( line )
  line.npc.talk = nil
  if ( line.sound ) then sbaudio.Stop( line.sound ) line.sound = nil end
end

function GJ.SpeechStop()
  if ( current ) then silence( current ) end
  current, queue, envelopes = nil, {}, {}
end

-- stop the line being said and keep it, to say it again later
function GJ.SpeechHold()
  if ( not current ) then return end
  silence( current )
  local line = current
  current, envelopes = nil, {}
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
  source = source:gsub( "^%s*\"?", "" ):gsub( "\"?%s*$", "" )
  if ( source == "" ) then GJ.Tell( "gj_play <url or sound file below sound/>" ) return end
  GJ.SpeechStop()
  if ( source:match( "^https?://" ) ) then
    if ( #source >= 190 ) then GJ.Tell( "the url is too long" ) return end
    local queued, why = HTTP{ url = source, timeout = 30,
      success = function( code, data )
        if ( code ~= 200 or not IsValid( npc.body ) ) then GJ.Tell( "download failed: " .. code ) return end
        local function start( levels, seconds )
          sbaudio.Play{ url = source, entity = npc.body, delay = 1 }
          npc.talk = { start = gpGlobals.curtime() + 1, levels = levels, length = seconds }
        end
        if ( data:sub( 1, 4 ) == "OggS" ) then start( nil, 5 )
        elseif ( not measure( data, start ) ) then GJ.Tell( "not a WAV or OGG file" ) end
      end,
      failed = function( reason ) GJ.Tell( "download failed: " .. reason ) end }
    if ( not queued ) then GJ.Tell( "download failed: " .. tostring( why ) ) end
    return
  end
  local path = "sound/" .. source
  if ( source:find( "..", 1, true ) or not filesystem.FileExists( path, "GAME" ) ) then GJ.Tell( "no such sound" ) return end
  _R.CBaseEntity.PrecacheSound( source )
  local size = filesystem.Size( path, "GAME" )
  local data = ""
  if ( size <= 8 * 1024 * 1024 ) then
    pcall( function()
      local file = filesystem.Open( path, "rb", "GAME" )
      local _, text = filesystem.Read( size, file )
      filesystem.Close( file )
      data = text
    end )
  end
  local function start( levels, seconds )
    if ( not IsValid( npc.body ) ) then return end
    local length = npc.body:EmitSound( source )
    npc.talk = { start = gpGlobals.curtime(), levels = levels, length = seconds or length or 3 }
  end
  if ( not measure( data, start ) ) then start( nil, nil ) end
end

local function think()
  local job = envelopes[ 1 ]
  if ( job ) then
    local ok, finished = pcall( measureStep, job )
    if ( not ok ) then GJ.Log( "lip sync: " .. tostring( finished ) ) end
    -- the list may have been cleared from inside done
    if ( ( not ok or finished ) and envelopes[ 1 ] == job ) then table.remove( envelopes, 1 ) end
  end

  local now = gpGlobals.curtime()
  for _, npc in ipairs( GJ.NPCs ) do
    if ( npc.talk and now > npc.talk.start + npc.talk.length + 0.2 ) then npc.talk = nil end
  end

  if ( current and current.ends and now >= current.ends ) then
    local line = current
    current = nil
    line.npc.talk = nil
    if ( line.done ) then GJ.Safe( line.done ) end
  end
  if ( not current and #queue > 0 and not ( GJ.Paused and GJ.Paused() ) ) then
    local line = table.remove( queue, 1 )
    if ( IsValid( line.npc.body ) ) then startLine( line ) end
  end
end

hook.add( "Think", "garrys_job_speech", function() GJ.Safe( think ) end )
