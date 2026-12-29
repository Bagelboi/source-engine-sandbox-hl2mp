-- A mock text editor made with the Derma library: a menu bar, a multi-line
-- field and a status line. The text is only held in memory; Lua in this game
-- cannot read or write files. Open it with the console command  texteditor

if not _CLIENT then return end

require( "concommand" )

local editor

local function countWords( text )
  local n = 0
  for _ in text:gmatch( "%S+" ) do n = n + 1 end
  return n
end

local function open()
  if IsValid( editor ) then editor:Close() end

  local frame = vgui.Create( "DFrame" )
  editor = frame
  frame:SetTitle( "Text editor" )
  frame:SetSize( math.min( 520, ScrW() - 40 ), math.min( 380, ScrH() - 40 ) )
  frame:Center()
  frame:SetSizable( true )
  frame:MakePopup()

  local bar = vgui.Create( "DMenuBar", frame )
  local status = vgui.Create( "DLabel", frame )
  status:Dock( BOTTOM )
  status:SetBright( true )
  status:SetTall( 18 )

  local text = vgui.Create( "DTextEntry", frame, "text" )
  text:Dock( FILL )
  text:DockMargin( 0, 3, 0, 0 )
  text:SetMultiline( true )
  text:SetTabInsert( 4 )
  text:SetFont( "DermaMono" )
  text:SetPlaceholderText( "Type here. The text stays in memory only." )
  frame.text, frame.status = text, status

  local function update()
    local line, column = text:GetCaretLineColumn()
    local from, to = text:GetSelection()
    status:SetText( string.format( "Line %d, column %d    %d characters%s", line, column,
                                   text:GetTextLength(), from and ( "    " .. ( to - from ) .. " selected" ) or "" ) )
  end
  -- the caret also moves with the mouse and the arrow keys
  function status:Think() update() end
  update()

  local wrap = true
  local file = bar:AddMenu( "File" )
  file:AddOption( "New", function()
    local function clear() text:SetText( "" ) text:RequestFocus() end
    if text:GetTextLength() == 0 then clear() return end
    Derma_Query( "Throw this text away?", "New", "Yes", clear, "No" )
  end )
  file:AddSpacer()
  file:AddOption( "Close", function() frame:Close() end )

  local edit = bar:AddMenu( "Edit" )
  edit:AddOption( "Undo", function() text:Undo() end )
  edit:AddOption( "Select all", function() text:RequestFocus() text:SelectAllText() end )
  edit:AddOption( "Insert text...", function()
    Derma_StringRequest( "Insert", "Text to insert at the caret:", "", function( value )
      text:InsertText( value )
      text:RequestFocus()
    end )
  end )

  local view = bar:AddMenu( "View" )
  local option = view:AddOption( "Word wrap" )
  option:SetIsCheckable( true )
  option:SetChecked( true )
  option.OnChecked = function( _, on )
    wrap = on
    text:SetLineWrap( on )
  end

  local tools = bar:AddMenu( "Tools" )
  tools:AddOption( "Word count", function()
    local value = text:GetText()
    local lines = select( 2, value:gsub( "\n", "" ) ) + 1
    Derma_Message( string.format( "%d words, %d characters, %d lines", countWords( value ),
                                  text:GetTextLength(), lines ), "Word count" )
  end )

  text:RequestFocus()
  return frame
end

concommand.Create( "texteditor", open, "Open the example text editor" )
