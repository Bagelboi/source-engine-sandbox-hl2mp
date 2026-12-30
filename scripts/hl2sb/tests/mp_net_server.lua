-- sbnet and the sb_extras module over a real connection (server end of test_mp.ps1)
include("netdata.lua")
include("sbwav.lua")
MPN = { up = 0 }
sbnet.Receive("t_up", function(ply, text) MPN.up = MPN.up + 1; MPN.from = ply; MPN.text = text end)

function MPN.send() sbnet.Send(MPT.guest(), "t_down", NetData(150000)) end

function MPN.create()
  MPN.ent = CreateEntityByName("sent_example")
  MPN.ent:SetAbsOrigin(MPT.guest():GetAbsOrigin() + Vector(80, 0, 40))
  MPN.ent:Spawn()
  MPN.ent:VPhysicsGetObject():EnableMotion(false)
end

function MPN.sound()
  if not sbaudio.PlayData then return print("MPTN|no module") end
  local id, why = sbaudio.PlayData({ data = SBWAV.tone(2, 0.5), players = MPT.guest(), delay = 0 })
  print("MPTN|sent|" .. tostring(id or why))
end

function MPN.speak()
  if not sbtts then return MPT.check("extras.speech", true, "SKIP") end
  local ok, why = sbtts.Speak({ text = "Hello from the server.", done = function(seconds, levels)
    MPT.check("extras.speech", type(seconds) == "number" and seconds > 0.5 and #levels > 5, tostring(seconds or levels))
  end })
  if not ok then MPT.check("extras.speech", false, why) end
end
