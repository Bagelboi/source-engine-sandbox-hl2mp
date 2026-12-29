-- util.JSONToTable and util.TableToJSON, both sides. Nothing is run: the text
-- is read character by character. Nesting is limited to 64 levels.

util = util or {}

local MAX_DEPTH = 64
local MAX_LENGTH = 16 * 1024 * 1024
local floor, char, format = math.floor, string.char, string.format

local escapes = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }

local function utf8char( n )
  if n < 0x80 then return char( n ) end
  if n < 0x800 then return char( 0xC0 + floor( n / 0x40 ), 0x80 + n % 0x40 ) end
  if n < 0x10000 then
    return char( 0xE0 + floor( n / 0x1000 ), 0x80 + floor( n / 0x40 ) % 0x40, 0x80 + n % 0x40 )
  end
  return char( 0xF0 + floor( n / 0x40000 ), 0x80 + floor( n / 0x1000 ) % 0x40,
               0x80 + floor( n / 0x40 ) % 0x40, 0x80 + n % 0x40 )
end

local bad = {}

local function skip( s, i ) return s:match( "^[ \t\r\n]*()", i ) end

local function readString( s, i )
  local parts = {}
  i = i + 1
  while true do
    local j = s:find( '["\\]', i )
    if not j then error( bad ) end
    parts[ #parts + 1 ] = s:sub( i, j - 1 )
    if s:sub( j, j ) == '"' then return table.concat( parts ), j + 1 end
    local e = s:sub( j + 1, j + 1 )
    if e == "u" then
      local hex = s:match( "^%x%x%x%x", j + 2 )
      if not hex then error( bad ) end
      local n = tonumber( hex, 16 )
      i = j + 6
      -- the second half of a pair
      if n >= 0xD800 and n < 0xDC00 then
        local low = s:match( "^\\u(%x%x%x%x)", i )
        local m = low and tonumber( low, 16 )
        if m and m >= 0xDC00 and m < 0xE000 then
          n = 0x10000 + ( n - 0xD800 ) * 0x400 + ( m - 0xDC00 )
          i = i + 6
        end
      end
      parts[ #parts + 1 ] = utf8char( n )
    else
      if not escapes[ e ] then error( bad ) end
      parts[ #parts + 1 ] = escapes[ e ]
      i = j + 2
    end
  end
end

local function readValue( s, i, depth )
  i = skip( s, i )
  local c = s:sub( i, i )
  if c == '"' then return readString( s, i ) end
  if c == "{" or c == "[" then
    if depth >= MAX_DEPTH then error( bad ) end
    local object = c == "{"
    local close = object and "}" or "]"
    local result, n = {}, 0
    i = skip( s, i + 1 )
    if s:sub( i, i ) == close then return result, i + 1 end
    while true do
      local key, value
      if object then
        i = skip( s, i )
        if s:sub( i, i ) ~= '"' then error( bad ) end
        key, i = readString( s, i )
        i = skip( s, i )
        if s:sub( i, i ) ~= ":" then error( bad ) end
        i = i + 1
      end
      value, i = readValue( s, i, depth + 1 )
      if object then
        result[ key ] = value
      else
        n = n + 1
        result[ n ] = value
      end
      i = skip( s, i )
      local d = s:sub( i, i )
      i = i + 1
      if d == close then return result, i end
      if d ~= "," then error( bad ) end
    end
  end
  if s:sub( i, i + 3 ) == "true" then return true, i + 4 end
  if s:sub( i, i + 4 ) == "false" then return false, i + 5 end
  if s:sub( i, i + 3 ) == "null" then return nil, i + 4 end
  local number = s:match( "^-?%d+%.?%d*[eE]?[+-]?%d*", i )
  local value = number and tonumber( number )
  if not value then error( bad ) end
  return value, i + #number
end

-- the value, or nil for text that is not JSON
function util.JSONToTable( json )
  if type( json ) ~= "string" or #json > MAX_LENGTH then return nil end
  local ok, value = pcall( function()
    local v, i = readValue( json, 1, 0 )
    if skip( json, i ) <= #json then error( bad ) end
    return v
  end )
  if ok then return value end
  return nil
end

local back = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function quote( s )
  return '"' .. s:gsub( '[%c"\\]', function( c ) return back[ c ] or format( "\\u%04x", c:byte() ) end ) .. '"'
end

local function writeValue( out, v, depth, pretty )
  local kind = type( v )
  if kind == "string" then
    out[ #out + 1 ] = quote( v )
  elseif kind == "number" then
    -- JSON has no infinity and no not-a-number
    if v ~= v or v == math.huge or v == -math.huge then out[ #out + 1 ] = "null"
    else out[ #out + 1 ] = format( "%.14g", v ) end
  elseif kind == "boolean" then
    out[ #out + 1 ] = tostring( v )
  elseif kind == "table" then
    if depth >= MAX_DEPTH then error( "the table is nested too deeply, or holds itself", 0 ) end
    local count, list = 0, true
    for k in pairs( v ) do
      count = count + 1
      if type( k ) ~= "number" or k < 1 or k ~= floor( k ) then list = false end
    end
    list = list and count == #v
    local keys = {}
    if not list then
      for k in pairs( v ) do
        if type( k ) == "string" or type( k ) == "number" then keys[ #keys + 1 ] = k end
      end
      table.sort( keys, function( a, b ) return tostring( a ) < tostring( b ) end )
    end
    local pad = pretty and "\n" .. string.rep( "  ", depth + 1 ) or ""
    out[ #out + 1 ] = list and "[" or "{"
    for i = 1, list and count or #keys do
      if i > 1 then out[ #out + 1 ] = "," end
      out[ #out + 1 ] = pad
      local key = list and i or keys[ i ]
      if not list then out[ #out + 1 ] = quote( tostring( key ) ) .. ( pretty and ": " or ":" ) end
      writeValue( out, v[ key ], depth + 1, pretty )
    end
    if pretty and count > 0 then out[ #out + 1 ] = "\n" .. string.rep( "  ", depth ) end
    out[ #out + 1 ] = list and "]" or "}"
  else
    out[ #out + 1 ] = "null"
  end
end

-- the text, or nil and why for a table that cannot be written
function util.TableToJSON( tbl, pretty )
  local out = {}
  local ok, why = pcall( writeValue, out, tbl, 0, pretty )
  if not ok then return nil, why end
  return table.concat( out )
end
