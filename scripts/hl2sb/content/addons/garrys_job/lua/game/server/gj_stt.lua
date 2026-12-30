-- Garry's Job (server): spoken answers. The client records while +gj_talk is
-- held and sends the WAV in parts ("gj_voice"); here it is put together and
-- written down by OpenAI, DeepInfra, ElevenLabs or a whisper.cpp server on this
-- computer.
-- The text then goes the way of a typed answer.

require( "hook" )

GJ = GJ or {}

-- 16 kHz, 16 bit, one channel
local BYTES_PER_SECOND = 32000

local incoming            -- { id, total, parts, size, at }

local function limit()
  return GJ_CONFIG.speech_to_text.max_seconds * BYTES_PER_SECOND + 64
end

local function fail( why )
  GJ.Tell( "Garry's Job: could not understand the recording: " .. why .. ". Type your answer instead." )
end

-- a multipart/form-data body; the file goes in as it is
local function multipart( fields, wav )
  local boundary
  repeat
    boundary = string.format( "gj-%08d%08d", random.RandomInt( 0, 99999999 ), random.RandomInt( 0, 99999999 ) )
  until not wav:find( boundary, 1, true )
  local out = {}
  for _, field in ipairs( fields ) do
    out[ #out + 1 ] = "--" .. boundary .. "\r\nContent-Disposition: form-data; name=\"" .. field[ 1 ] ..
                      "\"\r\n\r\n" .. field[ 2 ] .. "\r\n"
  end
  out[ #out + 1 ] = "--" .. boundary .. "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"answer.wav\"" ..
                    "\r\nContent-Type: audio/wav\r\n\r\n"
  out[ #out + 1 ] = wav
  out[ #out + 1 ] = "\r\n--" .. boundary .. "--\r\n"
  return table.concat( out ), "multipart/form-data; boundary=" .. boundary
end

local function localAddress( url )
  return url:match( "^http://127%.0%.0%.1[:/]" ) ~= nil or url:match( "^http://localhost[:/]" ) ~= nil
end

-- done( text ) or done( nil, why )
function GJ.Transcribe( wav, done )
  local backend = GJ.data.stt
  local cfg = GJ_CONFIG.speech_to_text[ backend ]
  if ( not cfg ) then done( nil, "unknown speech input" ) return end
  local fields, headers = {}, {}
  if ( backend == "local" ) then
    if ( not localAddress( cfg.url ) ) then done( nil, "the local address is not of this computer" ) return end
    fields = { { "response_format", "json" } }
  else
    local key = GJ.ApiKey( backend )
    if ( not key ) then done( nil, "there is no " .. backend .. " key in garrys_job_keys.cfg" ) return end
    if ( backend == "elevenlabs" ) then
      fields = { { "model_id", cfg.model } }
      headers = { [ "xi-api-key" ] = key }
    else
      fields = { { "model", cfg.model } }
      headers = { [ "Authorization" ] = "Bearer " .. key }
    end
  end
  local body, kind = multipart( fields, wav )
  local unreachable = backend == "local" and
    " (is whisper-server running, and sb_http_allow_local 1?)" or ""
  local queued, why = HTTP{
    url = cfg.url, method = "POST", type = kind, body = body, headers = headers,
    timeout = GJ_CONFIG.speech_to_text.timeout,
    success = function( code, answer )
      local data = util.JSONToTable( answer )
      if ( code ~= 200 ) then done( nil, backend .. ": " .. GJ.HttpWhy( code, answer ) ) return end
      if ( type( data ) ~= "table" or type( data.text ) ~= "string" ) then done( nil, "a bad answer" ) return end
      done( data.text )
    end,
    failed = function( reason ) done( nil, GJ.Scrub( reason ) .. unreachable ) end }
  if ( not queued ) then done( nil, GJ.Scrub( why ) .. unreachable ) end
end

local function finished( wav )
  if ( wav:sub( 1, 4 ) ~= "RIFF" or wav:sub( 9, 12 ) ~= "WAVE" ) then fail( "it is not a WAV file" ) return end
  GJ.Tell( "Garry's Job: writing down what you said (" .. GJ.data.stt .. ")..." )
  GJ.Transcribe( wav, function( text, why )
    if ( not text ) then fail( why ) return end
    text = text:gsub( "[\r\n]+", " " ):gsub( "^%s+", "" ):gsub( "%s+$", "" )
    -- whisper writes things like [BLANK_AUDIO] for silence
    if ( text == "" or text:match( "^[%[%(].*[%]%)]$" ) ) then fail( "nothing was heard" ) return end
    GJ.Tell( "You said: " .. text )
    GJ.Answer( text )
  end )
end

sbnet.Receive( "gj_voice", function( ply, message )
  if ( not GJ.IsHost( ply ) ) then return end
  local id, part, total, data = message:match( "^(%d+) (%d+) (%d+)\n(.*)$" )
  id, part, total = tonumber( id ), tonumber( part ), tonumber( total )
  if ( not data or total < 1 or total > 16 or part < 1 or part > total ) then return end
  if ( part == 1 ) then
    if ( not GJ.Interviewing() ) then GJ.Tell( "Garry's Job: start an interview before answering" ) return end
    incoming = { id = id, total = total, parts = {}, size = 0 }
  end
  -- messages arrive whole and in order
  if ( not incoming or incoming.id ~= id or incoming.total ~= total or part ~= #incoming.parts + 1 ) then return end
  incoming.parts[ part ] = data
  incoming.size = incoming.size + #data
  if ( incoming.size > limit() ) then
    incoming = nil
    fail( "it is too long" )
    return
  end
  if ( part == total ) then
    local wav = table.concat( incoming.parts )
    incoming = nil
    finished( wav )
  end
end )
