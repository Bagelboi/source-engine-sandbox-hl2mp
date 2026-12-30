include("testlib_load.lua")
local T = LUATEST

if not EX.present then
  for _, name in ipairs({ "tts_speak", "tts_no_voice", "tts_plain", "gesture_ends" }) do T.skip(name) end
  T.done("extras_after")
  return
end
T.ok("tts_speak", "the voice was made, with levels for it", function()
  local levels = EX.levels
  return type(EX.spoken) == "number" and EX.spoken > 1 and type(levels) == "table" and
         math.abs(#levels - EX.spoken * 20) <= 1, tostring(EX.spoken) .. " " .. (type(levels) == "table" and #levels or "")
end)
T.eq("tts_no_voice", "nil no such voice", function() return EX.novoice end)
T.ok("tts_plain", "XML in the text is not interpreted", function()
  return type(EX.plain) == "number" and EX.plain < 15, tostring(EX.plain)
end)
T.ok("gesture_ends", "the layer is empty again, the script's loops on", function()
  return sbox.GetLayer(EX.ent, 15) == -1 and sbox.GetLayer(EX.ent, 1) == EX.seq,
         sbox.GetLayer(EX.ent, 15) .. " after " .. EX.seconds .. " s"
end)
T.done("extras_after")
