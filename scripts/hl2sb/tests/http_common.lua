-- HTTP and JSON, both sides. Nothing here needs a network: what is checked is
-- what gets refused, and JSON
include("testlib_load.lua")
local T = LUATEST

T.ok("functions", "HTTP, http.Fetch and http.Post are there", function()
  return type(HTTP) == "function" and type(http.Fetch) == "function" and type(http.Post) == "function"
end)
T.ok("bad_requests", "schemes, control characters and reserved headers are refused at once", function()
  local bad = {
    { url = "file:///c:/windows/win.ini" }, { url = "ftp://example.com/" }, { url = "http://a\r\nb/" },
    { url = "http://example.com/", method = "TRACE" }, { url = "http://example.com/", headers = { Host = "x" } },
    { url = "http://example.com/", headers = { ["X-A"] = "1\r\nHost: x" } },
    { url = "http://example.com/", headers = { ["content-length"] = "1" } }, {},
  }
  for i, request in ipairs(bad) do
    local queued = HTTP(request)
    if queued ~= false then return false, "queued number " .. i end
  end
  return true, "all refused"
end)
-- the client refuses every variable scripts did not make, the server these
T.raises("cvar_protected", _CLIENT and "may only change" or "scripts cannot change", function()
  require("cvar")
  cvar.FindVar("sb_http_allow_local"):SetValue(1)
end)
T.ok("json", "tables go to JSON and back, and broken text gives nil", function()
  local text = util.TableToJSON({ a = { 1, 2.5, "x\n\"" }, b = true })
  local back = util.JSONToTable(text)
  local ok = text == '{"a":[1,2.5,"x\\n\\""],"b":true}' and back.a[2] == 2.5 and back.a[3] == 'x\n"' and back.b == true
  ok = ok and util.JSONToTable("{") == nil and util.JSONToTable(string.rep("[", 1000)) == nil
  ok = ok and util.JSONToTable('"\\u00e9"') == "\195\169" and util.JSONToTable("os.exit()") == nil
  local loop = {}
  loop.loop = loop
  return ok and util.TableToJSON(loop) == nil, text
end)

-- local addresses, by number and by name; answered on a later frame
LUATEST_HTTP = {}
for _, url in ipairs({ "http://127.0.0.1:1/", "http://localhost:1/", "http://[::1]:1/", "http://192.168.0.1/",
                       "http://[::ffff:127.0.0.1]:1/", "http://169.254.169.254/" }) do
  HTTP({ url = url, timeout = 5,
    success = function() LUATEST_HTTP[url] = "answered" end,
    failed = function(why) LUATEST_HTTP[url] = why end })
  LUATEST_HTTP[url] = false
end
T.done("http_common")
