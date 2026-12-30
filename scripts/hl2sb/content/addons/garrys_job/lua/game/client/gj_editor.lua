-- Garry's Job (client): the code editor of the computer. Opens on +use of a
-- gj_computer, or with the console command gj_editor. The server cannot tell the
-- client about a Use, so the key is watched here.  PENDING-LUA.md #3

if ( not _CLIENT ) then return end

require( "concommand" )
require( "hook" )

GJC = GJC or {}

local frame
local openat, submitat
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
    -- after the server has had time to fetch the code
    save( function() submitat = gpGlobals.realtime() + 1 end )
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
  if ( kept == "" ) then
    GJC.Bridge( "GET", "/doc/data", nil, function( ok, body )
      local data = ok and util.JSONToTable( body )
      if ( data and not typed and IsValid( text ) ) then
        kept = data.code or ""
        text:SetText( kept )
      end
    end )
  end
  text:RequestFocus()
end

local function lookingAtComputer()
  local ply = _R.CBasePlayer.GetLocalPlayer()
  if ( not IsValid( ply ) ) then return false end
  local start = ply:Weapon_ShootPosition()
  local forward = Vector()
  mathlib.AngleVectors( ply:EyeAngles(), forward )
  local tr = trace_t()
  UTIL.TraceLine( start, start + forward * GJ_CONFIG.computer.reach, _E.MASK.SOLID, ply, 0, tr )
  return IsValid( tr.m_pEnt ) and tr.m_pEnt:GetClassname() == "gj_computer"
end

hook.add( "KeyInput", "garrys_job_computer", function( down, key, binding )
  if ( down ~= 1 or binding ~= "+use" ) then return end
  local ok, yes = pcall( lookingAtComputer )
  -- a little later, so that the game sees the key come up again
  if ( ok and yes ) then openat = gpGlobals.realtime() + 0.25 end
end )

hook.add( "Think", "garrys_job_editor", function()
  if ( openat and gpGlobals.realtime() >= openat ) then
    openat = nil
    local ok, err = pcall( open )
    if ( not ok ) then dbg.Warning( "[garrys_job] " .. tostring( err ) .. "\n" ) end
  end
  if ( submitat and gpGlobals.realtime() >= submitat ) then
    submitat = nil
    GJC.Command( "submit" )
  end
end )

concommand.Create( "gj_editor", function() open() end, "Open Garry's Job's code editor", 0 )
