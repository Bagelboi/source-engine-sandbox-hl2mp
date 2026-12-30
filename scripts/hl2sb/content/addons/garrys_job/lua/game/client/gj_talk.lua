-- Garry's Job (client): push-to-talk. Bind a key to +gj_talk (console:
-- bind v +gj_talk): while it is held the microphone is recorded (sbmic of the
-- sb_extras module), and on release the answer goes to the server in parts.

if ( not _CLIENT ) then return end

require( "concommand" )
require( "hook" )

GJC = GJC or {}

-- an sbnet message holds 256 KB
local PART = 200 * 1024

local since, label
local recording = 0

local function show( text )
  if ( IsValid( label ) ) then label:Remove() end
  label = nil
  if ( not text ) then return end
  label = vgui.Create( "DLabel" )
  label:SetFont( "DermaLarge" )
  label:SetTextColor( Color( 255, 80, 80, 255 ) )
  label:SetText( text )
  label:SetSize( 320, 40 )
  label:SetPos( ( ScrW() - 320 ) / 2, 40 )
end

local function stop()
  if ( not since ) then return end
  since = nil
  show( nil )
  local wav = sbmic.Stop()
  -- a tap, not an answer
  if ( not wav or #wav < 16000 ) then return end
  local max = GJ_CONFIG.speech_to_text.max_seconds * 32000 + 44
  -- the header keeps saying the whole length, the server's decoder cuts to what is there
  if ( #wav > max ) then wav = wav:sub( 1, max ) end
  recording = recording + 1
  local total = math.ceil( #wav / PART )
  for part = 1, total do
    local ok, why = sbnet.SendToServer( "gj_voice",
      recording .. " " .. part .. " " .. total .. "\n" .. wav:sub( ( part - 1 ) * PART + 1, part * PART ) )
    if ( not ok ) then
      Derma_Message( "Could not send the recording (" .. tostring( why ) .. "). Type your answer.", "Garry's Job" )
      return
    end
  end
end

local function start()
  if ( since ) then return end
  if ( not sbmic ) then
    Derma_Message( "Push-to-talk needs sb_extras.dll. Type your answer in the chat.", "Garry's Job" )
    return
  end
  local ok, why = sbmic.Start()
  if ( not ok ) then
    Derma_Message( "Cannot record: " .. tostring( why ) .. ".\nType your answer in the chat.", "Garry's Job" )
    return
  end
  since = gpGlobals.realtime()
  show( "Recording..." )
end

concommand.Create( "+gj_talk", start, "Garry's Job: record a spoken answer while held", 0 )
concommand.Create( "-gj_talk", stop, "Garry's Job: send the spoken answer", 0 )

hook.add( "Think", "garrys_job_talk", function()
  if ( since and gpGlobals.realtime() - since >= GJ_CONFIG.speech_to_text.max_seconds ) then
    local ok, err = pcall( stop )
    if ( not ok ) then dbg.Warning( "[garrys_job] " .. tostring( err ) .. "\n" ) end
  end
end )
