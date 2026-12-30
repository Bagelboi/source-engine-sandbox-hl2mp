-- the sb_extras module (server). Without it these are skipped
include("testlib_load.lua")
local T = LUATEST
include("sbwav.lua")
local ply = UTIL.PlayerByIndex(1)
EX = { present = sbtts ~= nil }

local names = { "envelope", "envelope_steps", "envelope_broken", "envelope_path", "playdata_broken", "playdata_type",
  "playdata_too_large", "playdata", "playdata_rate", "tts_voices", "tts_refused", "tts_speak", "tts_no_voice",
  "tts_plain", "gesture", "gesture_refused" }

if not EX.present then
  T.ok("extras_absent", "none of the functions are there, and nothing else is missing", function()
    return sbaudio.PlayData == nil and sbaudio.Envelope == nil and sbox.PlayGesture == nil and
           type(sbaudio.Play) == "function" and type(sbox.SetLayer) == "function" and type(sbnet.Send) == "function"
  end)
  for _, name in ipairs(names) do T.skip(name) end
  T.done("extras")
  return
end
T.skip("extras_absent")

T.ok("envelope", "quiet then loud, the loudest step is 1", function()
  local levels, seconds = sbaudio.Envelope(SBWAV.tone(0.5, 0.25, 1), 20)
  local got = #levels .. " " .. string.format("%.2f %.2f %.2f", levels[1], levels[#levels], seconds)
  return got == "20 0.25 1.00 1.00", got
end)
T.raises("envelope_steps", "5 to 100", function() sbaudio.Envelope(SBWAV.tone(0.1, 1), 101) end)
T.ok("envelope_broken", "every broken file is refused with a reason", function()
  local bad = {}
  for name, data in pairs(SBWAV.broken()) do
    local levels, why = sbaudio.Envelope(data, 20)
    if levels ~= nil or type(why) ~= "string" then bad[#bad + 1] = name end
  end
  return #bad == 0, table.concat(bad, " ")
end)
T.ok("envelope_path", "only sound files below sound/", function()
  local bad = {}
  for _, path in ipairs({ "sound/../gameinfo.txt", "sound/no/such.wav", "gameinfo.txt", "sound/c:/a.wav",
                          "sound\\a.wav", "sound/a.txt" }) do
    if sbaudio.Envelope(path, 20) ~= nil then bad[#bad + 1] = path end
  end
  return #bad == 0, table.concat(bad, " ")
end)
T.ok("playdata_broken", "what is not a sound is refused", function()
  local bad = {}
  for name, data in pairs(SBWAV.broken()) do
    local id, why = sbaudio.PlayData({ data = data })
    if id ~= nil or type(why) ~= "string" then bad[#bad + 1] = name end
  end
  return #bad == 0, table.concat(bad, " ")
end)
T.raises("playdata_type", "string", function() sbaudio.PlayData({}) end)
T.ok("playdata_too_large", "over 32 MB is refused", function()
  local id, why = sbaudio.PlayData({ data = SBWAV.file(string.rep("\0", 32 * 1024 * 1024)) })
  return id == nil and why == "the file is too large", tostring(why)
end)
T.ok("playdata", "a sound is sent and has a number", function()
  local id, why = sbaudio.PlayData({ data = SBWAV.tone(1, 0.5), players = ply, delay = 0 })
  EX.id = id
  return type(id) == "number", tostring(why or id)
end)
T.ok("playdata_rate", "six in ten seconds", function()
  local taken, why = 1
  for i = 1, 8 do
    local id, reason = sbaudio.PlayData({ data = SBWAV.tone(0.1, 0.1), players = { ply } })
    if id then taken = taken + 1 else why = reason end
  end
  sbaudio.Stop()
  return taken == 6 and why == "too many sounds in a short time", taken .. " " .. tostring(why)
end)
T.ok("tts_voices", "there are voices", function()
  local voices = sbtts.Voices()
  return #voices > 0 and type(voices[1]) == "string", table.concat(voices, ", ")
end)
T.ok("tts_refused", "too long, empty, and a done that is no function", function()
  local a, b = sbtts.Speak({ text = string.rep("a ", 600) })
  local c = sbtts.Speak({ text = "" })
  local d = pcall(sbtts.Speak, { text = "x", done = 5 })
  return a == false and b == "the text is too long" and c == false and d == false, tostring(b)
end)
-- the answers come later, extras_after.lua looks at them. The speech rate
-- limit is the sound's, so wait out the test above first
EX.speak = function()
  sbtts.Speak({ text = "The quick brown fox jumps over the lazy dog.", entity = ply,
                done = function(seconds, levels) EX.spoken, EX.levels = seconds or levels, levels end })
  sbtts.Speak({ text = "hello", voice = "no such voice at all",
                done = function(seconds, why) EX.novoice = tostring(seconds) .. " " .. tostring(why) end })
  -- read out as it stands, not taken as SAPI's XML, which would be 20 s of silence
  sbtts.Speak({ text = "<silence msec=\"20000\"/>", done = function(seconds, why) EX.plain = seconds or why end })
end

local npc = assert(SB.SpawnObject(ply, "npc", "citizen", ply:GetAbsOrigin() + Vector(-150, -100, 8), QAngle(0, 30, 0))).ent
local ent = assert(SB.Animate(ply, npc))
EX.ent = ent
T.ok("gesture", "plays once on the highest layer, the script's own stay", function()
  -- the first gesture that takes time: some are poses of one frame
  local poses = 0
  for i = 0, sbox.SequenceCount(ent) - 1 do
    if ent:GetSequenceName(i):lower():find("g_") or ent:GetSequenceName(i):lower():find("gesture") then
      local seconds, why = sbox.PlayGesture(ent, i, 1, 0, 0)
      if seconds and seconds > 0.5 then EX.seq = i break end
      if why == "that sequence has no length" then poses = poses + 1 end
      sbox.StopAll(ent)
    end
  end
  assert(EX.seq, "no gesture with a length, " .. poses .. " poses")
  sbox.StopAll(ent)
  sbox.SetLayer(ent, 1, EX.seq)
  local seconds, why = sbox.PlayGesture(ent, EX.seq, 0.8, 0.1, 0.1)
  local again = sbox.PlayGesture(ent, EX.seq)
  EX.seconds = seconds or 0
  local last = 15
  return type(seconds) == "number" and seconds > 0 and again == seconds and sbox.GetLayer(ent, last) == EX.seq
         and sbox.GetLayer(ent, last - 1) == -1 and sbox.GetLayer(ent, 1) == EX.seq,
         tostring(seconds or why) .. " " .. sbox.GetLayer(ent, last)
end)
T.ok("gesture_refused", "bad sequence, and an entity that is not animated", function()
  local a = sbox.PlayGesture(ent, -1)
  local b = sbox.PlayGesture(ent, sbox.SequenceCount(ent))
  local c = pcall(sbox.PlayGesture, ply, 0)
  return a == nil and b == nil and c == false
end)
T.done("extras")
