-- Garry's Job (client): the menu, console command gj_menu. Long texts go to and
-- from the server through the bridge's mailbox, commands through
-- engine.RequestSandbox.  PENDING-LUA.md #3

if ( not _CLIENT ) then return end

require( "concommand" )
require( "hook" )

GJC = GJC or {}

-- done( ok, body )
function GJC.Bridge( method, path, body, done )
  local function finish( ok, answer )
    if ( done ) then
      local good, err = pcall( done, ok, answer )
      if ( not good ) then dbg.Warning( "[garrys_job] " .. tostring( err ) .. "\n" ) end
    end
  end
  local queued, why = HTTP{
    url = GJ_CONFIG.bridge.url .. path, method = method, body = body,
    type = "text/plain; charset=utf-8",
    headers = { [ GJ_CONFIG.bridge.header ] = "1" }, timeout = 10,
    success = function( code, answer ) finish( code == 200, answer ) end,
    failed = function( reason ) finish( false, reason ) end,
  }
  if ( not queued ) then finish( false, why ) end
end

function GJC.Command( cmd, arg )
  if ( arg ) then engine.RequestSandbox( "gj", cmd, arg ) else engine.RequestSandbox( "gj", cmd ) end
end

-- hand a long text to the server
function GJC.Send( what, text, done )
  GJC.Bridge( "PUT", "/doc/c_" .. what, text, function( ok, why )
    if ( ok ) then
      GJC.Command( "push", what )
      if ( done ) then done() end
    else
      Derma_Message( "The bridge is not reachable (" .. tostring( why ) .. ").\nRun bridge/start_bridge.cmd and type " ..
                     "sb_http_allow_local 1 in the console.", "Garry's Job" )
    end
  end )
end

local frame
local ui = {}
local dirty = {}                      -- field name -> time of the last key
local setting = false
local polling, nextpoll, datarev = false, 0, nil
local nexthello = 0

local function setText( entry, text )
  if ( entry:GetValue() == text ) then return end
  setting = true
  entry:SetText( text )
  setting = false
end

-- send edited fields
local function flush( all )
  local now = gpGlobals.realtime()
  for name, at in pairs( dirty ) do
    if ( ( all or now - at > 1.5 ) and IsValid( ui[ name ] ) ) then
      dirty[ name ] = nil
      GJC.Send( name, ui[ name ]:GetValue() )
    end
  end
end

-- the conversation as a screenplay
local function screenplay( lines )
  local out = { "INT. INTERVIEW ROOM - DAY", "" }
  for _, line in ipairs( lines or {} ) do
    out[ #out + 1 ] = "                    " .. tostring( line.who ):upper()
    if ( line.note and line.note ~= "neutral" ) then out[ #out + 1 ] = "               (" .. line.note .. ")" end
    local row = ""
    for word in tostring( line.text ):gmatch( "%S+" ) do
      if ( #row + #word > 48 and row ~= "" ) then
        out[ #out + 1 ] = "          " .. row
        row = ""
      end
      row = row == "" and word or ( row .. " " .. word )
    end
    if ( row ~= "" ) then out[ #out + 1 ] = "          " .. row end
    out[ #out + 1 ] = ""
  end
  return table.concat( out, "\n" )
end

local function showState( state )
  ui.status:SetText( "State: " .. tostring( state.state ) .. "   question " .. tostring( state.questions or 0 ) .. "/" ..
                     tostring( state.max or 0 ) .. "   " .. tostring( state.status or "" ) )
  ui.panel:SetText( table.concat( state.panel or {}, ",   " ) )
  local text = screenplay( state.lines )
  if ( text ~= ui.logtext ) then
    ui.logtext = text
    ui.log:SetText( text )
    ui.log:GotoTextEnd()
  end
end

local function showData( data )
  datarev = data.rev
  if ( not dirty.desc and not ui.desc:HasFocus() ) then setText( ui.desc, data.desc or "" ) end
  if ( not dirty.resume and not ui.resume:HasFocus() ) then setText( ui.resume, data.resume or "" ) end
  if ( not ui.link:HasFocus() ) then setText( ui.link, data.link or "" ) end
  ui.provider:SetValue( data.provider or "" )
  ui.history:Clear()
  local entries = data.history or {}
  for i = #entries, 1, -1 do
    local e = entries[ i ]
    local title = tostring( e.desc or "" ):gsub( "[#\r\n]+", " " ):sub( 1, 50 )
    local line = ui.history:AddLine( tostring( e.date ), tostring( e.grade ), title )
    line.entry = e
  end
end

local function poll()
  flush( false )
  local now = gpGlobals.realtime()
  if ( polling or now < nextpoll ) then return end
  nextpoll = now + 1
  polling = true
  local window = frame
  GJC.Bridge( "GET", "/doc/state", nil, function( ok, body )
    polling = false
    if ( not IsValid( window ) or window ~= frame ) then return end
    if ( not ok ) then
      ui.status:SetText( "Bridge not reachable: run bridge/start_bridge.cmd and set sb_http_allow_local 1" )
      -- a bridge started just now is empty: ask the server to fill it again
      if ( gpGlobals.realtime() >= nexthello ) then
        nexthello = gpGlobals.realtime() + 5
        GJC.Command( "hello" )
      end
      return
    end
    local state = util.JSONToTable( body )
    if ( not state ) then return end
    showState( state )
    if ( state.datarev ~= datarev ) then
      GJC.Bridge( "GET", "/doc/data", nil, function( got, text )
        local data = got and util.JSONToTable( text )
        if ( data and IsValid( window ) and window == frame ) then showData( data ) end
      end )
    end
  end )
end

local function page( sheet, name )
  local panel = vgui.Create( "DPanel", sheet )
  sheet:AddSheet( name, panel )
  return panel
end

local function button( parent, text, click )
  local b = vgui.Create( "DButton", parent )
  b:SetText( text )
  b.DoClick = click
  return b
end

local function row( parent, side )
  local p = vgui.Create( "DPanel", parent )
  p:Dock( side or TOP )
  p:SetTall( 26 )
  p:DockMargin( 2, 2, 2, 2 )
  p:SetPaintBackground( false )
  return p
end

local function document( parent, name, hint )
  local text = vgui.Create( "DTextEntry", parent )
  text:Dock( FILL )
  text:SetMultiline( true )
  text:SetFont( "DermaMono" )
  text:SetPlaceholderText( hint )
  text.OnChange = function()
    if ( not setting ) then dirty[ name ] = gpGlobals.realtime() end
  end
  ui[ name ] = text
  return text
end

local function open()
  if ( IsValid( frame ) ) then frame:Remove() end
  ui, dirty, datarev, polling = {}, {}, nil, false

  frame = vgui.Create( "DFrame" )
  frame:SetTitle( "Garry's Job" )
  frame:SetSize( math.min( 760, ScrW() - 40 ), math.min( 560, ScrH() - 40 ) )
  frame:Center()
  frame:SetSizable( true )
  frame:MakePopup()
  frame.OnClose = function() flush( true ) end

  local sheet = vgui.Create( "DPropertySheet", frame )
  sheet:Dock( FILL )

  -- interview
  local talk = page( sheet, "Interview" )
  local bar = row( talk )
  for _, item in ipairs( { { "Start", "start" }, { "Stop", "stop" }, { "Restart", "restart" }, { "Pause / go on", "pause" } } ) do
    local b = button( bar, item[ 1 ], function() GJC.Command( item[ 2 ] ) end )
    b:Dock( LEFT )
    b:SetWide( 100 )
    b:DockMargin( 0, 0, 4, 0 )
  end
  ui.provider = vgui.Create( "DComboBox", bar )
  ui.provider:Dock( RIGHT )
  ui.provider:SetWide( 120 )
  ui.provider:AddChoice( "openai" )
  ui.provider:AddChoice( "deepinfra" )
  ui.provider.OnSelect = function( _, index, value ) GJC.Command( "provider", value ) end

  ui.status = vgui.Create( "DLabel", talk )
  ui.status:Dock( TOP )
  ui.status:SetWrap( true )
  ui.status:SetTall( 34 )
  ui.status:SetText( "Waiting for the bridge..." )
  ui.panel = vgui.Create( "DLabel", talk )
  ui.panel:Dock( TOP )
  ui.panel:SetTall( 18 )
  ui.panel:SetText( "" )

  local answer = row( talk, BOTTOM )
  local say = vgui.Create( "DTextEntry", answer )
  local function submit()
    local value = say:GetValue()
    if ( value ~= "" ) then GJC.Send( "say", value, function() if ( IsValid( say ) ) then say:SetText( "" ) end end ) end
  end
  local send = button( answer, "Answer", submit )
  send:Dock( RIGHT )
  send:SetWide( 90 )
  say:Dock( FILL )
  say:SetPlaceholderText( "Your answer (or use the chat)" )
  say.OnEnter = submit

  ui.log = vgui.Create( "RichText", talk )
  ui.log:Dock( FILL )
  ui.log:SetFont( "DermaMono" )

  -- job description
  local desc = page( sheet, "Job description" )
  local linkrow = row( desc )
  local fetch = button( linkrow, "Fetch details", function()
    dirty.desc = nil
    GJC.Send( "link", ui.link:GetValue() )
  end )
  fetch:Dock( RIGHT )
  fetch:SetWide( 110 )
  ui.link = vgui.Create( "DTextEntry", linkrow )
  ui.link:Dock( FILL )
  ui.link:SetPlaceholderText( "Link to a job description" )
  document( desc, "desc", "Job description (Markdown). Saved by itself." )

  -- resume
  document( page( sheet, "Resume" ), "resume", "Your resume (Markdown). Saved by itself." )

  -- past interviews
  local past = page( sheet, "History" )
  ui.history = vgui.Create( "DListView", past )
  ui.history:Dock( TOP )
  ui.history:SetTall( 140 )
  ui.history:SetMultiSelect( false )
  ui.history:AddColumn( "Date" )
  ui.history:AddColumn( "Grade" )
  ui.history:AddColumn( "Job" )
  local detail = vgui.Create( "DTextEntry", past )
  detail:Dock( FILL )
  detail:SetMultiline( true )
  detail:SetEditable( false )
  ui.history.OnRowSelected = function( _, id, line )
    local e = line.entry
    if ( not e ) then return end
    detail:SetText( "GRADE: " .. tostring( e.grade ) .. "\n" .. tostring( e.feedback ) .. "\n\nJOB DESCRIPTION\n" ..
                    tostring( e.desc ) .. "\n\nRESUME\n" .. tostring( e.resume ) .. "\n\nTRANSCRIPT\n" ..
                    tostring( e.transcript ) )
  end

  GJC.Command( "hello" )
  nextpoll, nexthello = 0, 0
end

hook.add( "Think", "garrys_job_menu", function()
  if ( not IsValid( frame ) ) then return end
  local ok, err = pcall( poll )
  if ( not ok ) then dbg.Warning( "[garrys_job] " .. tostring( err ) .. "\n" ) end
end )

concommand.Create( "gj_menu", function()
  open()
end, "Open Garry's Job", 0 )
