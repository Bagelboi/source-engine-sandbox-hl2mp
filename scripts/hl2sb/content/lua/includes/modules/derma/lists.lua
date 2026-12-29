-- Scrolling, menus, combo box, list view, property sheet, categories, tree and
-- menu bar. After Garry's Mod's public lua/vgui and lua/derma/derma_menus.lua
-- (Facepunch, garrysmod repository).

local P = _R.Panel
local floor, max, min = math.floor, math.max, math.min

---------------------------------------------------------------- DVScrollBar --

local GRIP = {}
function GRIP:Paint( w, h ) derma.SkinHook( "Paint", "ScrollBarGrip", self, w, h ) end
function GRIP:OnMousePressed( code )
  if code ~= MOUSE_LEFT then return end
  local _, y = self:CursorPos()
  self.Depressed = true
  self.m_iGrab = y
  self:MouseCapture( true )
end
function GRIP:OnMouseReleased() self.Depressed = false self:MouseCapture( false ) end
function GRIP:OnCursorMoved()
  if not self.Depressed then return end
  local bar = self:GetParent()
  local _, y = bar:CursorPos()
  local room = bar:GetTall() - self:GetTall()
  if room > 0 then bar:SetScroll( ( y - self.m_iGrab ) / room * bar:GetCanvasRange() ) end
end
derma.DefineControl( "DScrollBarGrip", "", GRIP, "Panel" )

local PANEL = {}
function PANEL:Init()
  self.m_fScroll, self.m_iBar, self.m_iCanvas = 0, 1, 1
  self.btnGrip = vgui.Create( "DScrollBarGrip", self )
  self:SetWide( 15 )
end
function PANEL:GetCanvasRange() return max( 0, self.m_iCanvas - self.m_iBar ) end
function PANEL:SetUp( bar, canvas )
  self.m_iBar, self.m_iCanvas = max( 1, bar ), max( 1, canvas )
  self.Enabled = canvas > bar
  self:SetScroll( self.m_fScroll )
  P.InvalidateLayout( self )
end
function PANEL:GetScroll() return self.m_fScroll end
function PANEL:SetScroll( value )
  value = max( 0, min( self:GetCanvasRange(), value ) )
  local changed = value ~= self.m_fScroll
  self.m_fScroll = value
  P.InvalidateLayout( self )
  if changed then
    local parent = self:GetParent()
    if parent.OnVScroll then parent:OnVScroll( -value ) end
  end
end
function PANEL:AddScroll( delta )
  local before = self.m_fScroll
  self:SetScroll( before + delta * 30 )
  return before ~= self.m_fScroll
end
function PANEL:AnimateTo( value ) self:SetScroll( value ) end
function PANEL:OnMouseWheeled( delta ) return self:AddScroll( -delta ) end
function PANEL:OnMousePressed( code )
  if code ~= MOUSE_LEFT then return end
  local _, y = self:CursorPos()
  local _, grip = self.btnGrip:GetPos()
  self:SetScroll( self.m_fScroll + ( y < grip and -self.m_iBar or self.m_iBar ) )
end
function PANEL:PerformLayout( w, h )
  local tall = max( 16, floor( h * min( 1, self.m_iBar / self.m_iCanvas ) ) )
  local range = self:GetCanvasRange()
  self.btnGrip:SetPos( 0, range > 0 and floor( self.m_fScroll / range * ( h - tall ) ) or 0 )
  self.btnGrip:SetSize( w, min( h, tall ) )
end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "VScrollBar", self, w, h ) end
derma.DefineControl( "DVScrollBar", "a vertical scroll bar", PANEL, "Panel" )

--------------------------------------------------------------- DScrollPanel --

-- the panel the children really go into
local CANVAS = {}
function CANVAS:PerformLayout()
  local _, h = self:ChildrenSize()
  h = h + self.__padding[ 4 ]
  if h ~= self:GetTall() then
    P.SetTall( self, h )
    P.InvalidateLayout( self:GetParent() )
  end
end
function CANVAS:OnChildAdded( child ) P.InvalidateLayout( self ) end
derma.DefineControl( "DScrollCanvas", "", CANVAS, "Panel" )

PANEL = {}
function PANEL:Init()
  self.pnlCanvas = vgui.Create( "DScrollCanvas", self )
  self.VBar = vgui.Create( "DVScrollBar", self )
  self:SetSize( 120, 100 )
  -- from here on new children go into the canvas
  self.__canvas = self.pnlCanvas
end
function PANEL:GetCanvas() return self.pnlCanvas end
function PANEL:GetVBar() return self.VBar end
function PANEL:AddItem( panel ) panel:SetParent( self.pnlCanvas ) P.InvalidateLayout( self.pnlCanvas ) end
function PANEL:Clear() self.pnlCanvas:Clear() P.InvalidateLayout( self.pnlCanvas ) end
function PANEL:OnVScroll( offset ) P.SetPos( self.pnlCanvas, 0, floor( offset ) ) end
function PANEL:OnMouseWheeled( delta ) return self.VBar:OnMouseWheeled( delta ) end
function PANEL:SetPadding( p ) self.pnlCanvas:DockPadding( p, p, p, p ) end
function PANEL:Rebuild() P.InvalidateLayout( self.pnlCanvas ) end
function PANEL:PerformLayout( w, h )
  P.InvalidateLayout( self.pnlCanvas )
  local tall = self.pnlCanvas:GetTall()
  local bar = tall > h
  self.VBar:SetVisible( bar )
  self.VBar:SetPos( w - 15, 0 )
  self.VBar:SetSize( 15, h )
  self.VBar:SetUp( h, tall )
  P.SetSize( self.pnlCanvas, bar and w - 15 or w, tall )
  P.SetPos( self.pnlCanvas, 0, -floor( self.VBar:GetScroll() ) )
end
function PANEL:ScrollToChild( child )
  self:InvalidateLayout( true )
  local _, y = child:GetPos()
  self.VBar:SetScroll( y - self:GetTall() / 2 + child:GetTall() / 2 )
end
derma.DefineControl( "DScrollPanel", "a panel that scrolls", PANEL, "Panel" )

---------------------------------------------------------------------- DMenu --

local openMenus = {}

local function prune()
  for i = #openMenus, 1, -1 do
    if not IsValid( openMenus[ i ] ) then table.remove( openMenus, i ) end
  end
end

function CloseDermaMenus()
  prune()
  local list = openMenus
  openMenus = {}
  for _, menu in ipairs( list ) do menu:Hide() if menu.m_bDeleteSelf then menu:Remove() end end
end

local OPTION = {}
function OPTION:Init()
  self.m_iAlign = 4
  self:SetTextInset( 12, 0 )
  self:SetSize( 100, 20 )
end
function OPTION:Paint( w, h )
  derma.SkinHook( "Paint", "MenuOption", self, w, h )
  if self.SubMenu then draw.SimpleText( ">", "DermaDefault", w - 8, h / 2, self:GetStateColor(), 2, 1 ) end
  if self.m_bChecked then derma.Box( 3, h / 2 - 3, 6, 6, self:GetStateColor() ) end
end
function OPTION:GetStateColor()
  local skin = derma.GetDefaultSkin()
  if self.__disabled then return skin.colDisabled end
  return self.Hovered and skin.colBright or skin.colText
end
function OPTION:OnCursorEntered()
  self.Hovered = true
  self.m_menu:OpenSubMenu( self )
end
function OPTION:DoClick()
  if self.SubMenu then self.m_menu:OpenSubMenu( self ) return end
  if self.m_bCheckable then self:SetChecked( not self.m_bChecked ) end
  local func = self.m_func
  CloseDermaMenus()
  if func then func( self ) end
end
function OPTION:SetChecked( b )
  b = b and true or false
  if b == self.m_bChecked then return end
  self.m_bChecked = b
  if self.OnChecked then self:OnChecked( b ) end
end
function OPTION:GetChecked() return self.m_bChecked end
function OPTION:SetIsCheckable( b ) self.m_bCheckable = b end
function OPTION:SetIcon() end
function OPTION:AddSubMenu()
  local sub = vgui.Create( "DMenu" )
  sub:SetDeleteSelf( false )
  sub:Hide()
  self.SubMenu = sub
  return sub
end
function OPTION:OnRemove() if self.SubMenu then self.SubMenu:Remove() end end
derma.DefineControl( "DMenuOption", "a line of a menu", OPTION, "DButton" )

local SPACER = {}
function SPACER:Paint( w, h ) surface.DrawSetColor( derma.GetDefaultSkin().colBorder ) surface.DrawFilledRect( 6, 2, w - 6, 3 ) end
derma.DefineControl( "DMenuSpacer", "", SPACER, "Panel" )

PANEL = {}
function PANEL:Init()
  self.m_bDeleteSelf = true
  self.m_items = {}
  self.m_iMinWidth = 100
  self:Hide()
end
function PANEL:SetDeleteSelf( b ) self.m_bDeleteSelf = b end
function PANEL:GetDeleteSelf() return self.m_bDeleteSelf end
function PANEL:SetMinimumWidth( w ) self.m_iMinWidth = w end
function PANEL:ChildCount() return #self.m_items end
function PANEL:GetChild( i ) return self.m_items[ i ] end
function PANEL:AddOption( text, func )
  local option = vgui.Create( "DMenuOption", self )
  option.m_menu, option.m_func = self, func
  option:SetText( text )
  self.m_items[ #self.m_items + 1 ] = option
  return option
end
function PANEL:AddSpacer()
  local spacer = vgui.Create( "DMenuSpacer", self )
  spacer:SetSize( 100, 5 )
  self.m_items[ #self.m_items + 1 ] = spacer
  return spacer
end
function PANEL:AddSubMenu( text, func )
  local option = self:AddOption( text, func )
  return option:AddSubMenu(), option
end
function PANEL:OpenSubMenu( option )
  if self.m_openSub and self.m_openSub ~= option.SubMenu and IsValid( self.m_openSub ) then
    self.m_openSub:Hide()
    self.m_openSub = nil
  end
  local sub = option.SubMenu
  if not sub then return end
  local x, y = option:LocalToScreen( option:GetWide(), 0 )
  sub:Open( x, y, true )
  self.m_openSub = sub
end
function PANEL:SizeAll()
  local wide, y = self.m_iMinWidth, 2
  for _, item in ipairs( self.m_items ) do
    if item.GetContentSize then
      local w = item:GetContentSize()
      wide = max( wide, w + 24 )
    end
  end
  for _, item in ipairs( self.m_items ) do
    P.SetPos( item, 0, y )
    P.SetSize( item, wide, item:GetTall() )
    y = y + item:GetTall()
  end
  P.SetSize( self, wide, y + 2 )
  return wide, y + 2
end
-- at the cursor, or at x, y on the screen
function PANEL:Open( x, y, keepOthers )
  if not keepOthers then CloseDermaMenus() end
  if not x then x, y = input.GetCursorPos() end
  local w, h = self:SizeAll()
  local sw, sh = surface.GetScreenSize()
  if x + w > sw then x = sw - w end
  if y + h > sh then y = max( 0, y - h ) end
  P.SetVisible( self, true )
  P.MakePopup( self )
  -- the keyboard stays where it was
  P.SetKeyBoardInputEnabled( self, false )
  P.SetPos( self, floor( x ), floor( y ) )
  P.MoveToFront( self )
  self.m_bWasDown = true
  prune()
  openMenus[ #openMenus + 1 ] = self
end
-- a press outside every open menu closes them all
function PANEL:DermaThink()
  local down = input.IsMouseDown( MOUSE_LEFT ) or input.IsMouseDown( MOUSE_RIGHT )
  if down and not self.m_bWasDown and openMenus[ 1 ] == self then
    prune()
    local inside = false
    for _, menu in ipairs( openMenus ) do
      if menu:IsCursorInside() then inside = true end
    end
    if not inside then CloseDermaMenus() end
  end
  self.m_bWasDown = down
end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "Menu", self, w, h ) end
derma.DefineControl( "DMenu", "a popup menu", PANEL, "Panel" )

function DermaMenu( parentmenu, parent )
  if not parentmenu then CloseDermaMenus() end
  return vgui.Create( "DMenu", parent )
end

------------------------------------------------------------------ DComboBox --

PANEL = {}
function PANEL:Init()
  self.m_iAlign = 4
  self:SetTextInset( 6, 0 )
  self:SetText( "" )
  self.Choices, self.Data = {}, {}
  self:SetSize( 120, 22 )
end
function PANEL:Clear()
  self.Choices, self.Data, self.selected = {}, {}, nil
  self:SetText( "" )
end
function PANEL:AddChoice( value, data, select )
  local i = #self.Choices + 1
  self.Choices[ i ], self.Data[ i ] = tostring( value ), data
  if select then self:ChooseOptionID( i ) end
  return i
end
function PANEL:GetOptionText( i ) return self.Choices[ i ] end
function PANEL:GetOptionData( i ) return self.Data[ i ] end
function PANEL:GetSelectedID() return self.selected end
function PANEL:GetSelected()
  if self.selected then return self.Choices[ self.selected ], self.Data[ self.selected ] end
end
function PANEL:ChooseOption( value, index )
  self:SetText( value )
  self.selected = index
  self:OnSelect( index, value, self.Data[ index ] )
end
function PANEL:ChooseOptionID( i )
  if self.Choices[ i ] then self:ChooseOption( self.Choices[ i ], i ) end
end
function PANEL:SetValue( value ) self:SetText( value ) end
function PANEL:GetValue() return self:GetText() end
function PANEL:OnSelect( index, value, data ) end
function PANEL:OpenMenu()
  if IsValid( self.Menu ) and P.IsVisible( self.Menu ) then CloseDermaMenus() return end
  if #self.Choices == 0 then return end
  local menu = DermaMenu()
  self.Menu = menu
  menu:SetMinimumWidth( self:GetWide() )
  local me = self
  for i, value in ipairs( self.Choices ) do
    menu:AddOption( value, function() me:ChooseOption( value, i ) end )
  end
  menu:Open( self:LocalToScreen( 0, self:GetTall() ) )
end
function PANEL:IsMenuOpen() return IsValid( self.Menu ) and P.IsVisible( self.Menu ) end
function PANEL:DoClick() self:OpenMenu() end
function PANEL:Paint( w, h )
  derma.SkinHook( "Paint", "Button", self, w, h )
  draw.SimpleText( "v", "DermaDefault", w - 10, h / 2, self:GetStateColor(), 1, 1 )
end
function PANEL:OnRemove() if IsValid( self.Menu ) then self.Menu:Remove() end end
derma.DefineControl( "DComboBox", "a drop down list", PANEL, "DButton" )

------------------------------------------------------------------ DListView --

local CELL_PAD = 4

local LINE = {}
function LINE:Init()
  self.m_values = {}
  self:SetText( "" )
  self:SetCursor( "arrow" )
  self:SetSize( 100, 18 )
end
function LINE:GetColumnText( i ) return self.m_values[ i ] or "" end
function LINE:SetColumnText( i, value ) self.m_values[ i ] = value end
function LINE:GetValue( i ) return self:GetColumnText( i ) end
function LINE:SetValue( i, value ) self:SetColumnText( i, value ) end
function LINE:GetID() return self.m_iID end
function LINE:IsSelected() return self.m_bSelected and true or false end
function LINE:SetSelected( b ) self.m_bSelected = b and true or false end
function LINE:IsLineSelected() return self:IsSelected() end
function LINE:Paint( w, h ) derma.SkinHook( "Paint", "ListViewLine", self, w, h ) end
function LINE:DermaPaintOver( w, h )
  local list = self.m_list
  local x = 0
  local skin = derma.GetDefaultSkin()
  local color = self.m_bSelected and skin.colBright or skin.colText
  for i, wide in ipairs( list:ColumnWidths() ) do
    local value = tostring( self.m_values[ i ] or "" )
    -- cut to the column
    while value ~= "" and draw.GetTextSize( value, "DermaDefault" ) > wide - CELL_PAD * 2 do
      value = value:sub( 1, -2 )
    end
    draw.SimpleText( value, "DermaDefault", x + CELL_PAD, h / 2, color, 0, 1 )
    x = x + wide
  end
end
function LINE:DoClick()
  self.m_list:ClickLine( self )
  self.m_list:OnRowSelected( self.m_iID, self )
  if self.OnSelect then self:OnSelect() end
end
function LINE:DoDoubleClick() self.m_list:DoDoubleClick( self.m_iID, self ) end
function LINE:DoRightClick()
  if not self.m_bSelected then self.m_list:ClickLine( self ) end
  self.m_list:OnRowRightClick( self.m_iID, self )
end
derma.DefineControl( "DListView_Line", "", LINE, "DButton" )

local HEADER = {}
function HEADER:DoClick()
  self.m_bDesc = not self.m_bDesc
  self.m_list:SortByColumn( self.m_iID, self.m_bDesc )
end
function HEADER:SetFixedWidth( w ) self.m_iFixed = w P.InvalidateLayout( self.m_list ) end
function HEADER:SetWidth( w ) self:SetFixedWidth( w ) end
function HEADER:SetName( name ) self:SetText( name ) end
derma.DefineControl( "DListView_Column", "", HEADER, "DButton" )

PANEL = {}
function PANEL:Init()
  self.Columns, self.Lines, self.Sorted = {}, {}, {}
  self.m_bMulti = true
  self.pnlList = vgui.Create( "DScrollPanel", self )
  self:SetSize( 200, 120 )
end
function PANEL:SetMultiSelect( b ) self.m_bMulti = b end
function PANEL:SetHeaderHeight() end
function PANEL:SetSortable( b ) self.m_bUnsortable = not b end
function PANEL:ColumnWidths()
  local total = self:GetWide() - ( self.pnlList.VBar:IsVisible() and 15 or 0 ) - 2
  local free, count = total, 0
  for _, column in ipairs( self.Columns ) do
    if column.m_iFixed then free = free - column.m_iFixed else count = count + 1 end
  end
  local widths = {}
  for i, column in ipairs( self.Columns ) do
    widths[ i ] = column.m_iFixed or floor( max( 0, free ) / max( 1, count ) )
  end
  return widths
end
function PANEL:AddColumn( name )
  local column = vgui.Create( "DListView_Column", self )
  column.m_list, column.m_iID = self, #self.Columns + 1
  column:SetText( name )
  self.Columns[ column.m_iID ] = column
  P.InvalidateLayout( self )
  return column
end
function PANEL:AddLine( ... )
  local line = vgui.Create( "DListView_Line", self.pnlList )
  line.m_list = self
  line.m_iID = #self.Lines + 1
  for i = 1, select( "#", ... ) do line.m_values[ i ] = ( select( i, ... ) ) end
  self.Lines[ line.m_iID ] = line
  self.Sorted[ #self.Sorted + 1 ] = line
  P.InvalidateLayout( self )
  return line
end
function PANEL:GetLines() return self.Lines end
function PANEL:GetLine( id ) return self.Lines[ id ] end
function PANEL:RemoveLine( id )
  local line = self.Lines[ id ]
  if not line then return end
  for i, other in ipairs( self.Sorted ) do
    if other == line then table.remove( self.Sorted, i ) break end
  end
  self.Lines[ id ] = nil
  line:Remove()
  P.InvalidateLayout( self )
end
function PANEL:Clear()
  for _, line in ipairs( self.Sorted ) do line:Remove() end
  self.Lines, self.Sorted = {}, {}
  P.InvalidateLayout( self )
end
function PANEL:ClearSelection()
  for _, line in ipairs( self.Sorted ) do line.m_bSelected = false end
end
function PANEL:ClickLine( line )
  local ctrl = input.IsKeyDown( KEY_LCONTROL ) or input.IsKeyDown( KEY_RCONTROL )
  if self.m_bMulti and ctrl then
    line.m_bSelected = not line.m_bSelected
    return
  end
  self:ClearSelection()
  line.m_bSelected = true
end
function PANEL:SelectItem( line ) self:ClickLine( line ) self:OnRowSelected( line.m_iID, line ) end
function PANEL:GetSelected()
  local selected = {}
  for _, line in ipairs( self.Sorted ) do
    if line.m_bSelected then selected[ #selected + 1 ] = line end
  end
  return selected
end
function PANEL:GetSelectedLine()
  for _, line in ipairs( self.Sorted ) do
    if line.m_bSelected then return line.m_iID, line end
  end
end
function PANEL:SortByColumn( i, desc )
  if self.m_bUnsortable then return end
  table.sort( self.Sorted, function( a, b )
    if desc then a, b = b, a end
    local va, vb = a.m_values[ i ], b.m_values[ i ]
    if type( va ) == "number" and type( vb ) == "number" then return va < vb end
    return tostring( va ) < tostring( vb )
  end )
  P.InvalidateLayout( self )
end
function PANEL:OnRowSelected( id, line ) end
function PANEL:OnRowRightClick( id, line ) end
function PANEL:DoDoubleClick( id, line ) end
function PANEL:PerformLayout( w, h )
  local x = 1
  for i, wide in ipairs( self:ColumnWidths() ) do
    self.Columns[ i ]:SetPos( x, 1 )
    self.Columns[ i ]:SetSize( wide, 20 )
    x = x + wide
  end
  self.pnlList:SetPos( 1, 21 )
  self.pnlList:SetSize( w - 2, h - 22 )
  local y = 0
  for i, line in ipairs( self.Sorted ) do
    line.m_bAlt = i % 2 == 0
    P.SetPos( line, 0, y )
    P.SetSize( line, w - 2, 18 )
    y = y + 18
  end
  P.InvalidateLayout( self.pnlList:GetCanvas() )
  P.InvalidateLayout( self.pnlList )
end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "ListView", self, w, h ) end
derma.DefineControl( "DListView", "a table", PANEL, "Panel" )

------------------------------------------------------------- DPropertySheet --

local TAB = {}
function TAB:Paint( w, h )
  self.m_bActive = self.m_sheet.m_activeTab == self
  derma.SkinHook( "Paint", "Tab", self, w, h )
end
function TAB:DoClick() self.m_sheet:SetActiveTab( self ) end
function TAB:GetPanel() return self.m_panel end
derma.DefineControl( "DTab", "", TAB, "DButton" )

PANEL = {}
function PANEL:Init()
  self.Items = {}
  self:SetSize( 300, 200 )
end
function PANEL:AddSheet( label, panel )
  local tab = vgui.Create( "DTab", self )
  tab.m_sheet, tab.m_panel = self, panel
  tab:SetText( label )
  panel:SetParent( self )
  panel:SetVisible( false )
  local sheet = { Name = label, Tab = tab, Panel = panel }
  self.Items[ #self.Items + 1 ] = sheet
  if not self.m_activeTab then self:SetActiveTab( tab ) end
  P.InvalidateLayout( self )
  return sheet
end
function PANEL:GetItems() return self.Items end
function PANEL:GetActiveTab() return self.m_activeTab end
function PANEL:SetActiveTab( tab )
  local old = self.m_activeTab
  if old == tab then return end
  if old then P.SetVisible( old.m_panel, false ) end
  self.m_activeTab = tab
  P.SetVisible( tab.m_panel, true )
  P.InvalidateLayout( self )
  P.InvalidateLayout( tab.m_panel )
  if old then self:OnActiveTabChanged( old, tab ) end
end
function PANEL:SwitchToName( name )
  for _, sheet in ipairs( self.Items ) do
    if sheet.Name == name then self:SetActiveTab( sheet.Tab ) return true end
  end
  return false
end
function PANEL:OnActiveTabChanged( old, new ) end
function PANEL:PerformLayout( w, h )
  local x = 0
  for _, sheet in ipairs( self.Items ) do
    local wide = sheet.Tab:GetContentSize() + 6
    P.SetPos( sheet.Tab, x, 0 )
    P.SetSize( sheet.Tab, wide, 21 )
    x = x + wide
    P.SetPos( sheet.Panel, 4, 25 )
    P.SetSize( sheet.Panel, max( 0, w - 8 ), max( 0, h - 29 ) )
  end
end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "PropertySheet", self, w, h ) end
derma.DefineControl( "DPropertySheet", "tabs", PANEL, "Panel" )

------------------------------------------------------- DCollapsibleCategory --

local HEAD = {}
function HEAD:Init() self.m_iAlign = 4 self:SetTextInset( 6, 0 ) end
function HEAD:Paint( w, h ) derma.SkinHook( "Paint", "CategoryHeader", self, w, h ) end
function HEAD:GetStateColor() return derma.GetDefaultSkin().colBright end
function HEAD:DoClick() self:GetParent():Toggle() end
derma.DefineControl( "DCategoryHeader", "", HEAD, "DButton" )

PANEL = {}
function PANEL:Init()
  self.m_bExpanded = true
  self.Header = vgui.Create( "DCategoryHeader", self )
  self:SetSize( 150, 20 )
end
function PANEL:SetLabel( label ) self.Header:SetText( label ) end
function PANEL:SetContents( panel )
  self.Contents = panel
  panel:SetParent( self )
  P.InvalidateLayout( self )
end
-- a button in the category, made the first time there are no other contents
function PANEL:Add( name )
  if not self.Contents then
    local list = vgui.Create( "DSizeToContents", self )
    self:SetContents( list )
  end
  if type( name ) ~= "string" then name:SetParent( self.Contents ) name:Dock( TOP ) return name end
  local button = vgui.Create( "DButton", self.Contents )
  button:SetText( name )
  button:Dock( TOP )
  P.InvalidateLayout( self.Contents )
  return button
end
function PANEL:GetExpanded() return self.m_bExpanded end
function PANEL:SetExpanded( b )
  self.m_bExpanded = b and true or false
  P.InvalidateLayout( self )
end
function PANEL:Toggle()
  self:SetExpanded( not self.m_bExpanded )
  self:OnToggle( self.m_bExpanded )
end
function PANEL:OnToggle( expanded ) end
function PANEL:PerformLayout( w )
  P.SetPos( self.Header, 0, 0 )
  P.SetSize( self.Header, w, 20 )
  local h = 20
  local contents = self.Contents
  if contents then
    P.SetVisible( contents, self.m_bExpanded )
    P.SetPos( contents, 0, 20 )
    P.SetWide( contents, w )
    if self.m_bExpanded then
      P.InvalidateLayout( contents, true )
      h = h + contents:GetTall()
    end
  end
  if h ~= self:GetTall() then
    P.SetTall( self, h )
    local parent = self:GetParent()
    if parent.__derma then P.InvalidateLayout( parent ) end
  end
end
derma.DefineControl( "DCollapsibleCategory", "a header that folds away its contents", PANEL, "Panel" )

-- as tall as its children
PANEL = {}
function PANEL:PerformLayout()
  local _, h = self:ChildrenSize()
  if h ~= self:GetTall() then
    P.SetTall( self, h )
    local parent = self:GetParent()
    if parent.__derma then P.InvalidateLayout( parent ) end
  end
end
function PANEL:Paint() end
derma.DefineControl( "DSizeToContents", "", PANEL, "DPanel" )

PANEL = {}
function PANEL:Add( name )
  local category = vgui.Create( "DCollapsibleCategory", self )
  category:SetLabel( name )
  category:Dock( TOP )
  category:DockMargin( 0, 0, 0, 2 )
  return category
end
derma.DefineControl( "DCategoryList", "categories under each other", PANEL, "DScrollPanel" )

---------------------------------------------------------------------- DTree --

local ROW = {}
function ROW:Init() self.m_iAlign = 4 self:SetSize( 100, 17 ) self:SetCursor( "arrow" ) end
function ROW:Paint( w, h )
  local node = self.m_node
  if node.m_tree.m_selected == node then derma.Box( 0, 0, w, h, derma.GetDefaultSkin().colSelected ) end
  if #node.ChildNodes > 0 then
    draw.SimpleText( node.m_bExpanded and "-" or "+", "DermaDefaultBold", 7, h / 2, self:GetStateColor(), 1, 1 )
  end
end
function ROW:GetStateColor()
  local skin = derma.GetDefaultSkin()
  if self.__disabled then return skin.colDisabled end
  return self.m_node.m_tree.m_selected == self.m_node and skin.colBright or skin.colText
end
function ROW:DoClick()
  local node = self.m_node
  if self:CursorPos() < 15 and #node.ChildNodes > 0 then
    node:SetExpanded( not node.m_bExpanded )
    return
  end
  node.m_tree:SetSelectedItem( node )
  node:DoClick()
end
function ROW:DoDoubleClick()
  local node = self.m_node
  node:SetExpanded( not node.m_bExpanded )
end
function ROW:DoRightClick()
  local node = self.m_node
  node.m_tree:SetSelectedItem( node )
  node:DoRightClick()
end
derma.DefineControl( "DTree_Row", "", ROW, "DButton" )

local NODE = {}
function NODE:Init()
  self.ChildNodes = {}
  self.Label = vgui.Create( "DTree_Row", self )
  self.Label.m_node = self
  self.Label:SetTextInset( 18, 0 )
  self:SetSize( 100, 17 )
end
function NODE:SetText( text ) self.Label:SetText( text ) end
function NODE:GetText() return self.Label:GetText() end
function NODE:SetIcon() end
function NODE:GetChildNodes() return self.ChildNodes end
function NODE:AddNode( text )
  local node = vgui.Create( "DTree_Node", self )
  node.m_tree, node.m_parentNode = self.m_tree, self
  node:SetText( text )
  self.ChildNodes[ #self.ChildNodes + 1 ] = node
  self:Relayout()
  return node
end
function NODE:Relayout()
  local node = self
  while node do
    P.InvalidateLayout( node )
    node = node.m_parentNode
  end
  P.InvalidateLayout( self.m_tree )
end
function NODE:GetExpanded() return self.m_bExpanded and true or false end
function NODE:SetExpanded( b )
  self.m_bExpanded = b and true or false
  self:Relayout()
end
function NODE:DoClick() end
function NODE:DoRightClick() end
function NODE:PerformLayout( w )
  P.SetPos( self.Label, 0, 0 )
  P.SetSize( self.Label, w, 17 )
  local y = 17
  for _, node in ipairs( self.ChildNodes ) do
    P.SetVisible( node, self.m_bExpanded and true or false )
    if self.m_bExpanded then
      P.SetPos( node, 14, y )
      P.SetWide( node, max( 0, w - 14 ) )
      P.InvalidateLayout( node, true )
      y = y + node:GetTall()
    end
  end
  if y ~= self:GetTall() then
    P.SetTall( self, y )
    local parent = self:GetParent()
    if parent.__derma then P.InvalidateLayout( parent ) end
  end
end
derma.DefineControl( "DTree_Node", "", NODE, "Panel" )

PANEL = {}
function PANEL:Init() self.RootNodes = {} end
function PANEL:AddNode( text )
  local node = vgui.Create( "DTree_Node", self )
  node.m_tree = self
  node:SetText( text )
  node:Dock( TOP )
  self.RootNodes[ #self.RootNodes + 1 ] = node
  return node
end
function PANEL:GetSelectedItem() return self.m_selected end
function PANEL:SetSelectedItem( node )
  self.m_selected = node
  if node then self:OnNodeSelected( node ) end
end
function PANEL:OnNodeSelected( node ) end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "Tree", self, w, h ) end
derma.DefineControl( "DTree", "a tree", PANEL, "DScrollPanel" )

------------------------------------------------------------------- DMenuBar --

PANEL = {}
function PANEL:Init()
  self.Menus = {}
  self:SetTall( 24 )
  self:Dock( TOP )
end
function PANEL:AddOrGetMenu( name )
  if self.Menus[ name ] then return self.Menus[ name ] end
  local menu = vgui.Create( "DMenu" )
  menu:SetDeleteSelf( false )
  self.Menus[ name ] = menu
  local button = vgui.Create( "DButton", self )
  button:SetText( name )
  button.m_bPaintBackground = false
  button:Dock( LEFT )
  button:SetWide( button:GetContentSize() )
  function button:Paint( w, h )
    if self.Hovered then derma.SkinHook( "Paint", "Button", self, w, h ) end
  end
  function button:DoClick()
    if P.IsVisible( menu ) then CloseDermaMenus() return end
    menu:Open( self:LocalToScreen( 0, self:GetTall() ) )
  end
  P.InvalidateLayout( self )
  return menu
end
function PANEL:AddMenu( name ) return self:AddOrGetMenu( name ) end
function PANEL:OnRemove()
  for _, menu in pairs( self.Menus ) do menu:Remove() end
end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "MenuBar", self, w, h ) end
derma.DefineControl( "DMenuBar", "a bar of menus", PANEL, "Panel" )
