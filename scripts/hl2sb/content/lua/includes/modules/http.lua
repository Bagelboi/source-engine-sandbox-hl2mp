-- http.Fetch and http.Post as in Garry's Mod, on top of HTTP() (C++, lhttp.cpp).
-- Both the server and the client have them.

local HTTP = HTTP
if not HTTP then return end

local function send( request, onSuccess, onFailure )
  request.success = function( code, body, headers )
    if onSuccess then onSuccess( body, #body, headers, code ) end
  end
  request.failed = function( reason )
    if onFailure then onFailure( reason ) end
  end
  local queued, reason = HTTP( request )
  if not queued and onFailure then onFailure( reason ) end
end

http = http or {}

function http.Fetch( url, onSuccess, onFailure, headers )
  send( { url = url, method = "GET", headers = headers }, onSuccess, onFailure )
end

function http.Post( url, parameters, onSuccess, onFailure, headers )
  send( { url = url, method = "POST", parameters = parameters, headers = headers,
          type = "application/x-www-form-urlencoded" }, onSuccess, onFailure )
end
