include("netdata.lua")
include("sbwav.lua")
MPN = { down = 0 }
sbnet.Receive("t_down", function(ply, text) MPN.down = MPN.down + 1; MPN.text = text end)

function MPN.watch()
  MPN.removed = 0
  for i = 0, 2047 do
    local e = sbox.EntityByIndex(i)
    if e ~= NULL and e:GetClassname() == "sent_example" then
      e.OnRemove = function() MPN.removed = MPN.removed + 1 end
    end
  end
end

function MPN.level()
  if not sound.PlayData then return MPT.check("extras.level", true, "SKIP") end
  local levels = sbaudio.Envelope(SBWAV.tone(1, 1), 10)
  sound.PlayData(SBWAV.tone(3, 0.5), "", function(channel, id, why)
    MPT.check("extras.level", channel ~= nil and #levels == 10 and channel:GetLevel() > 0.4,
              channel and channel:GetLevel() or why)
  end)
end
