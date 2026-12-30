include("testlib_load.lua")
local T = LUATEST
include("sbwav.lua")
EXC = { present = sound.PlayData ~= nil }

local names = { "client_envelope", "client_playdata_broken", "client_playdata", "client_playdata_rate",
  "client_no_speech" }

if not EXC.present then
  T.ok("client_extras_absent", "none of the functions are there", function()
    return sbaudio == nil and type(sound.PlayURL) == "function" and type(sbnet.SendToServer) == "function"
  end)
  for _, name in ipairs(names) do T.skip(name) end
  T.done("extras_client")
  return
end
T.skip("client_extras_absent")

T.ok("client_envelope", "the client measures too", function()
  local levels, seconds = sbaudio.Envelope(SBWAV.tone(0.5, 1, 0.5), 10)
  return #levels == 10 and math.abs(seconds - 1) < 0.01 and levels[1] == 1, #levels .. " " .. tostring(levels[10])
end)
T.ok("client_playdata", "a channel for the bytes", function()
  sound.PlayData(SBWAV.tone(8, 0.5), "", function(channel, id, why) EXC.channel, EXC.why = channel, why end)
  return EXC.channel ~= nil and EXC.channel:IsValid() and EXC.channel:GetLength() == 8, tostring(EXC.why or EXC.channel)
end)
T.ok("client_playdata_broken", "broken files are reported to the callback", function()
  local bad = {}
  for name, data in pairs(SBWAV.broken()) do
    local seen
    sound.PlayData(data, "", function(channel, id) seen = channel == nil and id end)
    -- after the six of the rate limit the number is 3
    if seen ~= 2 and seen ~= 3 then bad[#bad + 1] = name end
  end
  return #bad == 0, table.concat(bad, " ")
end)
T.ok("client_playdata_rate", "six in ten seconds", function()
  local last
  for i = 1, 8 do
    sound.PlayData(SBWAV.tone(0.1, 0.1), "noplay", function(channel, id) last = id end)
  end
  return last == 3, tostring(last)
end)
T.ok("client_no_speech", "speech is the server's", function() return sbtts == nil end)
T.done("extras_client")
