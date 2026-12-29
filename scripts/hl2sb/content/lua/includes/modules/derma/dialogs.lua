-- Derma_Message, Derma_Query and Derma_StringRequest. After Garry's Mod's public
-- lua/derma/derma_utils.lua (Facepunch, garrysmod repository).

local max = math.max

local function dialog( text, title, wide )
  local frame = vgui.Create( "DFrame" )
  frame:SetTitle( title or "Message" )
  local label = vgui.Create( "DLabel", frame )
  label:SetText( text or "" )
  label:SetContentAlignment( 5 )
  label:SetWrap( true )
  label:SetBright( true )
  wide = max( wide, 260 )
  local lines = label:GetLines( wide - 20 )
  local tall = draw.GetFontHeight( "DermaDefault" ) * #lines
  label:SetPos( 10, 32 )
  label:SetSize( wide - 20, tall )
  return frame, wide, 32 + tall + 8
end

local function buttons( frame, wide, y, list )
  local total = 0
  local made = {}
  for _, entry in ipairs( list ) do
    local button = vgui.Create( "DButton", frame )
    button:SetText( entry[ 1 ] )
    local w = max( 70, button:GetContentSize() )
    button:SetSize( w, 22 )
    total = total + w + 6
    made[ #made + 1 ] = button
    button.DoClick = function()
      local func = entry[ 2 ]
      if func then func() end
      frame:Close()
    end
  end
  wide = max( wide, total + 14 )
  local x = ( wide - total + 6 ) / 2
  for _, button in ipairs( made ) do
    button:SetPos( x, y )
    x = x + button:GetWide() + 6
  end
  frame:SetSize( wide, y + 30 )
  frame:Center()
  frame:MakePopup()
  return made
end

function Derma_Message( text, title, button )
  local frame, wide, y = dialog( text, title, 300 )
  buttons( frame, wide, y, { { button or "OK" } } )
  return frame
end

-- up to four pairs of a button text and a function
function Derma_Query( text, title, ... )
  local args, list = { ... }, {}
  for i = 1, 8, 2 do
    if args[ i ] then list[ #list + 1 ] = { args[ i ], args[ i + 1 ] } end
  end
  if not list[ 1 ] then list[ 1 ] = { "OK" } end
  local frame, wide, y = dialog( text, title, 300 )
  buttons( frame, wide, y, list )
  return frame
end

function Derma_StringRequest( title, text, default, onEnter, onCancel, okText, cancelText )
  local frame, wide, y = dialog( text, title, 320 )
  local entry = vgui.Create( "DTextEntry", frame )
  entry:SetPos( 10, y )
  entry:SetSize( wide - 20, 22 )
  entry:SetValue( default or "" )
  local function accept() if onEnter then onEnter( entry:GetValue() ) end end
  entry.OnEnter = function() accept() frame:Close() end
  buttons( frame, wide, y + 28, {
    { okText or "OK", accept },
    { cancelText or "Cancel", function() if onCancel then onCancel( entry:GetValue() ) end end },
  } )
  entry:RequestFocus()
  _R.TextEntry.SelectAllText( entry )
  return frame
end
