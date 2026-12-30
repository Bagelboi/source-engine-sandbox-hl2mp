-- Garry's Job (client): the code editor of the computer. The server says when a
-- gj_computer was used; also the console command gj_editor.

if ( not _CLIENT ) then return end

require( "concommand" )

GJC = GJC or {}

local frame
local kept = ""          -- the code, while this map runs

local function open()
  if ( IsValid( frame ) ) then frame:Remove() end
  frame = vgui.Create( "DFrame" )
  frame:SetTitle( "Computer" )
  frame:SetSize( math.min( 640, ScrW() - 40 ), math.min( 460, ScrH() - 40 ) )
  frame:Center()
  frame:SetSizable( true )
  frame:MakePopup()

  local bar = vgui.Create( "DPanel", frame )
  bar:Dock( BOTTOM )
  bar:SetTall( 26 )
  bar:SetPaintBackground( false )

  local text = vgui.Create( "DTextEntry", frame )
  text:Dock( FILL )
  text:SetMultiline( true )
  text:SetTabInsert( 4 )
  text:SetLineWrap( false )
  text:SetFont( "DermaMono" )
  text:SetPlaceholderText( "Write your code here" )
  text:SetText( kept )

  local typed = false
  text.OnChange = function()
    typed = true
    kept = text:GetValue()
  end

  local function save( done )
    kept = text:GetValue()
    GJC.Send( "code", kept, done )
  end

  local submit = vgui.Create( "DButton", bar )
  submit:Dock( RIGHT )
  submit:SetWide( 180 )
  submit:SetText( "Submit to interviewers" )
  submit.DoClick = function()
    -- messages arrive in order: the code is there first
    save( function() sbnet.SendToServer( "gj_submit", "" ) end )
  end

  local store = vgui.Create( "DButton", bar )
  store:Dock( RIGHT )
  store:SetWide( 80 )
  store:SetText( "Save" )
  store.DoClick = function() save() end

  frame.OnClose = function()
    if ( typed ) then save() end
  end

  -- what was saved before
  local data = GJC.Data and GJC.Data()
  if ( kept == "" and data ) then
    kept = data.code or ""
    text:SetText( kept )
  end
  text:RequestFocus()
end

sbnet.Receive( "gj_editor", function()
  local ok, err = pcall( open )
  if ( not ok ) then dbg.Warning( "[garrys_job] " .. tostring( err ) .. "\n" ) end
end )

concommand.Create( "gj_editor", function() open() end, "Open Garry's Job's code editor", 0 )
