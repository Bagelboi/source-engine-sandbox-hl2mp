-- the same long, binary text on both sides
function NetData(size)
  local block = {}
  for i = 0, 255 do block[#block + 1] = string.char(i) end
  block = table.concat(block)
  local out = {}
  for i = 1, math.ceil(size / 260) do out[i] = block .. string.format("%04d", i % 10000) end
  return table.concat(out):sub(1, size)
end
