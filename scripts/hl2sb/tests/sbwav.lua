-- test sounds made in Lua: 16 bit mono WAV
SBWAV = {}

local function le(value, bytes)
  local out = {}
  for i = 1, bytes do
    out[i] = string.char(value % 256)
    value = math.floor(value / 256)
  end
  return table.concat(out)
end
SBWAV.le = le

function SBWAV.file(data, rate, channels, bits, format)
  rate, channels, bits, format = rate or 11025, channels or 1, bits or 16, format or 1
  local fmt = le(format, 2) .. le(channels, 2) .. le(rate, 4) .. le(rate * channels * bits / 8, 4) ..
              le(channels * bits / 8, 2) .. le(bits, 2)
  return "RIFF" .. le(36 + #data, 4) .. "WAVEfmt " .. le(16, 4) .. fmt .. "data" .. le(#data, 4) .. data
end

-- a square wave, one amplitude from 0 to 1 for each part of the given seconds
function SBWAV.tone(seconds, ...)
  local out = {}
  for _, amplitude in ipairs({ ... }) do
    local value = math.floor(amplitude * 32000)
    local cycle = string.rep(le(value, 2), 10) .. string.rep(le((65536 - value) % 65536, 2), 10)
    out[#out + 1] = string.rep(cycle, math.floor(11025 * seconds / 20))
  end
  return SBWAV.file(table.concat(out))
end

-- files no decoder may trip over
function SBWAV.broken()
  local good = SBWAV.tone(0.1, 1)
  return {
    text = string.rep("not a sound at all ", 8),
    empty = "",
    header_only = good:sub(1, 44),
    no_channels = SBWAV.file(string.rep("\0", 400), 11025, 0),
    no_rate = SBWAV.file(string.rep("\0", 400), 0),
    odd_bits = SBWAV.file(string.rep("\0", 400), 11025, 1, 13),
    not_pcm = SBWAV.file(string.rep("\0", 400), 11025, 1, 16, 2),
    data_before_fmt = "RIFF" .. le(100, 4) .. "WAVEdata" .. le(60, 4) .. string.rep("\0", 60),
    huge_chunk = "RIFF" .. le(100, 4) .. "WAVEjunk" .. le(4294967295, 4) .. string.rep("\0", 60),
    ogg_garbage = "OggS" .. string.rep("\255", 200),
    cut_ogg = "OggS" .. string.rep("\0", 40),
  }
end
