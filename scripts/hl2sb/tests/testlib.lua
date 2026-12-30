-- Assertions for scripts/hl2sb/test_lua.ps1. Every result is one line:
--   @@T|phase|side|name|PASS or FAIL|expected|actual
-- The runner also checks that every name in manifest.txt reported, so a test
-- that never runs cannot count as passed.

local side = _CLIENT and "client" or "server"
local phase = TEST_PHASE or "?"
local tostring, print, pcall, type = tostring, print, pcall, type
local find, gsub = string.find, string.gsub

local function clean(v)
  return (gsub(tostring(v), "[\r\n|]", " "))
end

local function report(name, passed, expected, actual)
  print("@@T|" .. phase .. "|" .. side .. "|" .. name .. "|" ..
        (passed and "PASS" or "FAIL") .. "|" .. clean(expected) .. "|" .. clean(actual))
end

local T = { side = side, phase = phase }

-- for tests of the optional sb_extras module in a game without it
function T.skip(name)
  print("@@T|" .. phase .. "|" .. side .. "|" .. name .. "|SKIP|the sb_extras module|not installed")
end

-- fn returns the actual value
function T.eq(name, expected, fn)
  local ok, actual = pcall(fn)
  if not ok then return report(name, false, expected, "error: " .. tostring(actual)) end
  report(name, actual == expected, expected, actual)
end

-- fn returns a condition and, optionally, a description of what it saw
function T.ok(name, what, fn)
  local ok, cond, seen = pcall(fn)
  if not ok then return report(name, false, what, "error: " .. tostring(cond)) end
  report(name, cond and true or false, what, seen == nil and cond or seen)
end

-- fn has to raise an error containing text
function T.raises(name, text, fn)
  local ok, err = pcall(fn)
  report(name, not ok and find(tostring(err), text, 1, true) ~= nil,
         "error containing '" .. text .. "'", ok and "no error" or err)
end

-- fn returns what loadfile and friends return: nil and a message with text
function T.refused(name, text, fn)
  local ok, result, err = pcall(fn)
  if not ok then result, err = nil, result end
  report(name, result == nil and find(tostring(err), text, 1, true) ~= nil,
         "refused with '" .. text .. "'", result == nil and err or "loaded: " .. tostring(result))
end

function T.done(suite)
  print("@@DONE|" .. phase .. "|" .. side .. "|" .. suite)
end

return T
