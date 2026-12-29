-- The skin and the basic controls: DPanel, DLabel, DButton, DCheckBox,
-- DCheckBoxLabel, DFrame, DImage, DProgress. After Garry's Mod's public
-- lua/vgui and lua/skins (Facepunch, garrysmod repository).

local P = _R.Panel
local floor, max, min = math.floor, math.max, math.min

---------------------------------------------------------------------- skin --

local C = Color
local SKIN = {
  colFrame = C( 108, 111, 114, 250 ), colTitle = C( 70, 73, 78, 255 ), colOutline = C( 32, 34, 37, 255 ),
  colPanel = C( 232, 232, 232, 255 ), colText = C( 40, 40, 40, 255 ), colBright = C( 255, 255, 255, 255 ),
  colDisabled = C( 104, 104, 104, 255 ), colDisabledBright = C( 202, 202, 202, 255 ), colButton = C( 214, 216, 220, 255 ), colHover = C( 232, 240, 252, 255 ),
  colDown = C( 120, 170, 230, 255 ), colSelected = C( 40, 103, 190, 255 ), colHeaderHover = C( 52, 116, 205, 255 ), colField = C( 255, 255, 255, 255 ),
  colBorder = C( 100, 103, 107, 255 ), colBar = C( 190, 192, 196, 255 ), colClose = C( 200, 70, 60, 255 ),
}

local function box( x, y, w, h, fill, border )
  surface.DrawSetColor( fill )
  surface.DrawFilledRect( x, y, x + w, y + h )
  if border then
    surface.DrawSetColor( border )
    surface.DrawOutlinedRect( x, y, x + w, y + h )
  end
end
derma.Box = box

function SKIN:PaintPanel( panel, w, h )
  box( 0, 0, w, h, panel.m_bgColor or self.colPanel )
end
function SKIN:PaintFrame( panel, w, h )
  box( 0, 0, w, h, panel.m_bgColor or self.colFrame, self.colOutline )
  box( 1, 1, w - 2, 23, self.colTitle )
end
function SKIN:PaintButton( panel, w, h )
  local fill = self.colButton
  if panel.__disabled then fill = self.colBar
  elseif panel.Depressed then fill = self.colDown
  elseif panel.m_bSelected then fill = self.colSelected
  elseif panel.Hovered then fill = self.colHover end
  box( 0, 0, w, h, fill, self.colBorder )
end
function SKIN:PaintWindowCloseButton( panel, w, h )
  box( 0, 0, w, h, panel.Hovered and self.colClose or self.colBar, self.colOutline )
  surface.DrawSetColor( 20, 20, 20, 255 )
  local x, y = floor( w / 2 ) - 4, floor( h / 2 ) - 4
  surface.DrawLine( x, y, x + 9, y + 9 )
  surface.DrawLine( x + 8, y, x - 1, y + 9 )
end
function SKIN:PaintCheckBox( panel, w, h )
  local off = panel.__disabled
  box( 0, 0, w, h, off and self.colBar or self.colField, self.colBorder )
  if panel:GetChecked() then box( 3, 3, w - 6, h - 6, off and self.colDisabled or self.colSelected ) end
end
function SKIN:PaintTextEntry( panel, w, h )
  surface.DrawSetColor( panel:HasFocus() and self.colSelected or self.colBorder )
  surface.DrawOutlinedRect( 0, 0, w, h )
end
function SKIN:PaintProgress( panel, w, h )
  box( 0, 0, w, h, self.colField, self.colBorder )
  box( 1, 1, floor( ( w - 2 ) * panel:GetFraction() ), h - 2, self.colSelected )
end
function SKIN:PaintVScrollBar( panel, w, h ) box( 0, 0, w, h, self.colBar ) end
function SKIN:PaintScrollBarGrip( panel, w, h )
  box( 1, 0, w - 2, h, panel.Depressed and self.colDown or ( panel.Hovered and self.colHover or self.colButton ), self.colBorder )
end
function SKIN:PaintMenu( panel, w, h ) box( 0, 0, w, h, self.colPanel, self.colOutline ) end
function SKIN:PaintMenuOption( panel, w, h )
  if panel.Hovered and not panel.__disabled then box( 1, 0, w - 2, h, self.colSelected ) end
end
function SKIN:PaintMenuBar( panel, w, h ) box( 0, 0, w, h, self.colButton, self.colBorder ) end
function SKIN:PaintListView( panel, w, h ) box( 0, 0, w, h, self.colField, self.colBorder ) end
function SKIN:PaintListViewLine( panel, w, h )
  if panel.m_bSelected then box( 0, 0, w, h, self.colSelected )
  elseif panel.Hovered then box( 0, 0, w, h, self.colHover )
  elseif panel.m_bAlt then box( 0, 0, w, h, self.colPanel ) end
end
function SKIN:PaintTree( panel, w, h ) box( 0, 0, w, h, self.colField, self.colBorder ) end
function SKIN:PaintPropertySheet( panel, w, h ) box( 0, 20, w, h - 20, self.colPanel, self.colBorder ) end
function SKIN:PaintTab( panel, w, h )
  box( 0, panel.m_bActive and 0 or 2, w, h, panel.m_bActive and self.colPanel or self.colBar, self.colBorder )
  if panel.m_bActive then box( 1, 1, w - 2, 2, self.colSelected ) end
end
function SKIN:PaintCategoryHeader( panel, w, h )
  box( 0, 0, w, h, panel.Hovered and self.colHeaderHover or self.colSelected, self.colOutline )
end
function SKIN:PaintSlider( panel, w, h )
  surface.DrawSetColor( self.colOutline )
  surface.DrawFilledRect( 6, floor( h / 2 ) - 1, w - 6, floor( h / 2 ) + 1 )
end
function SKIN:PaintSliderKnob( panel, w, h )
  box( 0, 0, w, h, panel.Depressed and self.colDown or self.colButton, self.colOutline )
end

derma.DefineSkin( "Default", "drawn with surface", SKIN )

local function skin() return derma.GetDefaultSkin() end

-------------------------------------------------------------------- DPanel --

local PANEL = {}
function PANEL:Init() self.m_bPaintBackground = true end
function PANEL:Paint( w, h )
  if self.m_bPaintBackground then derma.SkinHook( "Paint", "Panel", self, w, h ) end
end
derma.DefineControl( "DPanel", "a box", PANEL, "Panel" )

-------------------------------------------------------------------- DLabel --

PANEL = {}

function PANEL:Init()
  self.m_strText = "Label"
  self.m_strFont = "DermaDefault"
  self.m_iAlign = 4
  self.m_iInsetX, self.m_iInsetY = 0, 0
  self:SetMouseInputEnabled( false )
  self:SetSize( 100, 20 )
end

function PANEL:SetText( text )
  self.m_strText = tostring( text )
  self.m_wrapped = nil
  if self.m_bAutoStretch then P.InvalidateLayout( self ) end
end
function PANEL:GetText() return self.m_strText end
function PANEL:SetValue( text ) self:SetText( text ) end
function PANEL:GetValue() return self.m_strText end
function PANEL:SetFont( font ) self.m_strFont = font self.m_wrapped = nil end
function PANEL:GetFont() return self.m_strFont end
function PANEL:SetTextColor( color ) self.m_textColor = color end
function PANEL:SetColor( color ) self.m_textColor = color end
function PANEL:GetTextColor() return self.m_textColor end
function PANEL:SetContentAlignment( align ) self.m_iAlign = align end
function PANEL:SetTextInset( x, y ) self.m_iInsetX, self.m_iInsetY = x, y or 0 end
function PANEL:GetTextInset() return self.m_iInsetX, self.m_iInsetY end
function PANEL:SetWrap( wrap ) self.m_bWrap = wrap and true or false self.m_wrapped = nil end
function PANEL:SetAutoStretchVertical( stretch ) self.m_bAutoStretch = stretch and true or false end
function PANEL:SetDark( b ) self.m_textColor = b and skin().colText or nil end
function PANEL:SetBright( b ) self.m_textColor = b and skin().colBright or nil end
function PANEL:SetHighlight( b ) self.m_textColor = b and skin().colSelected or nil end

-- the text as it is drawn, cut into lines
function PANEL:GetLines( w )
  w = w or self:GetWide()
  local cache = self.m_wrapped
  if cache and cache.w == w then return cache.lines end
  local font = derma.GetFont( self.m_strFont )
  local room = w - self.m_iInsetX * 2
  local lines = {}
  for paragraph in ( self.m_strText .. "\n" ):gmatch( "([^\n]*)\n" ) do
    if not self.m_bWrap then
      lines[ #lines + 1 ] = paragraph
    else
      local line = nil
      for word in paragraph:gmatch( "%S+" ) do
        local try = line and ( line .. " " .. word ) or word
        if draw.GetTextSize( try, font ) <= room then
          line = try
        else
          if line then lines[ #lines + 1 ] = line end
          -- a word wider than the label is cut, but not inside a character
          while #word > 1 and draw.GetTextSize( word, font ) > room do
            local cut = 1
            for i = 2, #word do
              local byte = word:byte( i )
              if byte < 128 or byte >= 192 then
                if draw.GetTextSize( word:sub( 1, i - 1 ), font ) > room then break end
                cut = i - 1
              end
            end
            lines[ #lines + 1 ] = word:sub( 1, cut )
            word = word:sub( cut + 1 )
          end
          line = word
        end
      end
      lines[ #lines + 1 ] = line or ""
    end
  end
  self.m_wrapped = { w = w, lines = lines }
  return lines
end

function PANEL:GetTextSize()
  local wide, tall = 0, 0
  local line = draw.GetFontHeight( self.m_strFont )
  for _, text in ipairs( self:GetLines() ) do
    wide, tall = max( wide, ( draw.GetTextSize( text, self.m_strFont ) ) ), tall + line
  end
  return wide, tall
end
function PANEL:GetContentSize()
  local w, h = self:GetTextSize()
  return w + self.m_iInsetX * 2, h + self.m_iInsetY * 2
end

function PANEL:SizeToContents()
  local w, h = self:GetContentSize()
  self:SetSize( w, h )
end
function PANEL:SizeToContentsX( add ) local w = self:GetContentSize() self:SetWide( w + ( add or 0 ) ) end
function PANEL:SizeToContentsY( add ) local _, h = self:GetContentSize() self:SetTall( h + ( add or 0 ) ) end

function PANEL:PerformLayout()
  if self.m_bAutoStretch then
    local _, h = self:GetContentSize()
    if h ~= self:GetTall() then self:SetTall( h ) end
  end
end

-- is it drawn straight on a window's grey, where dark text does not show
local seeThrough = { DCheckBoxLabel = true, DNumSlider = true, DSizeToContents = true, DScrollPanel = true,
                     DScrollCanvas = true, DCategoryList = true, DCollapsibleCategory = true }
function PANEL:OnFrame()
  local parent = self:GetParent()
  while parent and parent.__derma do
    if parent.lblTitle then
      -- not when a script paints the window its own way
      return parent.Paint == vgui.GetControlTable( "DFrame" ).Paint and not parent.m_bgColor
    end
    if not ( seeThrough[ parent.ClassName ] or parent.m_bPaintBackground == false ) then return false end
    parent = parent:GetParent()
  end
  return false
end

function PANEL:GetStateColor()
  if self.__disabled then
    return self:OnFrame() and skin().colDisabledBright or skin().colDisabled
  end
  if self.m_textColor then return self.m_textColor end
  return self:OnFrame() and skin().colBright or skin().colText
end

function PANEL:DermaPaintOver( w, h )
  if self.m_strText == "" then return end
  local align = self.m_iAlign
  local column = ( align - 1 ) % 3 -- 0 left, 1 middle, 2 right
  local row = floor( ( align - 1 ) / 3 ) -- 0 bottom, 1 middle, 2 top
  local lines = self:GetLines( w )
  local line = draw.GetFontHeight( self.m_strFont )
  local y = self.m_iInsetY
  if row == 1 then y = ( h - line * #lines ) / 2 elseif row == 0 then y = h - line * #lines - self.m_iInsetY end
  local x, xalign = self.m_iInsetX, TEXT_ALIGN_LEFT
  if column == 1 then x, xalign = w / 2, TEXT_ALIGN_CENTER elseif column == 2 then x, xalign = w - self.m_iInsetX, TEXT_ALIGN_RIGHT end
  local color = self:GetStateColor()
  for i, text in ipairs( lines ) do
    draw.SimpleText( text, self.m_strFont, x, y + ( i - 1 ) * line, color, xalign )
  end
end

function PANEL:SetClickable( b )
  self:SetMouseInputEnabled( b and true or false )
end

function PANEL:OnMousePressed( code )
  if self.__disabled then return end
  self.Depressed = true
  self.m_iPressed = code
  self:MouseCapture( true )
end

function PANEL:OnMouseReleased( code )
  self:MouseCapture( false )
  if not self.Depressed or self.m_iPressed ~= code then return end
  self.Depressed = false
  if self.__disabled or not self:IsCursorInside() then return end
  if code == MOUSE_LEFT then
    local now = gpGlobals.realtime()
    if self.m_fLastClick and now - self.m_fLastClick < 0.3 and self.DoDoubleClick then
      self.m_fLastClick = nil
      self:DoDoubleClick()
      return
    end
    self.m_fLastClick = now
    self:DoClick()
  elseif code == MOUSE_RIGHT then
    self:DoRightClick()
  elseif code == MOUSE_MIDDLE then
    self:DoMiddleClick()
  end
end
-- the second press of a double click
function PANEL:OnMouseDoublePressed( code ) self:OnMousePressed( code ) end

function PANEL:DoClick() end
function PANEL:DoRightClick() end
function PANEL:DoMiddleClick() end
function PANEL:IsDown() return self.Depressed and true or false end

derma.DefineControl( "DLabel", "text", PANEL, "Panel" )

------------------------------------------------------------------- DButton --

PANEL = {}
function PANEL:Init()
  self.m_iAlign = 5
  self.m_strText = "Button"
  self.m_bPaintBackground = true
  self:SetMouseInputEnabled( true )
  self:SetCursor( "hand" )
  self:SetSize( 100, 22 )
end
function PANEL:Paint( w, h )
  if self.m_bPaintBackground then derma.SkinHook( "Paint", "Button", self, w, h ) end
end
function PANEL:SetSelected( b ) self.m_bSelected = b and true or false end
function PANEL:IsSelected() return self.m_bSelected and true or false end
function PANEL:SetIsToggle( b ) self.m_bToggle = b end
-- a button is drawn on its own face, not on the window
function PANEL:GetStateColor()
  if self.__disabled then return skin().colDisabled end
  if self.m_textColor then return self.m_textColor end
  if not self.m_bPaintBackground then return self:OnFrame() and skin().colBright or skin().colText end
  return self.m_bSelected and not self.Depressed and skin().colBright or skin().colText
end
function PANEL:GetContentSize()
  local w, h = self:GetTextSize()
  return w + 16, h + 6
end
derma.DefineControl( "DButton", "a button", PANEL, "DLabel" )

----------------------------------------------------------------- DCheckBox --

PANEL = {}
function PANEL:Init()
  self.m_strText = ""
  self.m_bChecked = false
  self:SetSize( 15, 15 )
end
function PANEL:GetChecked() return self.m_bChecked end
function PANEL:SetChecked( value )
  self.m_bChecked = value and value ~= 0 and value ~= "0" and true or false
end
function PANEL:SetValue( value )
  local before = self.m_bChecked
  self:SetChecked( value )
  if before ~= self.m_bChecked then self:OnChange( self.m_bChecked ) end
end
function PANEL:Toggle() self:SetValue( not self.m_bChecked ) end
function PANEL:DoClick() self:Toggle() end
function PANEL:OnChange( value ) end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "CheckBox", self, w, h ) end
derma.DefineControl( "DCheckBox", "a tick box", PANEL, "DButton" )

------------------------------------------------------------ DCheckBoxLabel --

PANEL = {}
function PANEL:Init()
  self:SetSize( 150, 18 )
  self.Button = vgui.Create( "DCheckBox", self )
  self.Label = vgui.Create( "DLabel", self )
  self.Label:SetMouseInputEnabled( true )
  self.Label:SetCursor( "hand" )
  local me = self
  function self.Button:OnChange( value ) me:OnChange( value ) end
  function self.Label:DoClick() me:Toggle() end
  self.m_iIndent = 0
end
function PANEL:SetText( text ) self.Label:SetText( text ) P.InvalidateLayout( self ) end
function PANEL:GetText() return self.Label:GetText() end
function PANEL:SetTextColor( color ) self.Label:SetTextColor( color ) end
function PANEL:SetFont( font ) self.Label:SetFont( font ) end
function PANEL:SetDark( b ) self.Label:SetDark( b ) end
function PANEL:SetBright( b ) self.Label:SetBright( b ) end
function PANEL:SetIndent( indent ) self.m_iIndent = indent P.InvalidateLayout( self ) end
function PANEL:SetValue( value ) self.Button:SetValue( value ) end
function PANEL:SetChecked( value ) self.Button:SetChecked( value ) end
function PANEL:GetChecked() return self.Button:GetChecked() end
function PANEL:Toggle() self.Button:Toggle() end
function PANEL:OnChange( value ) end
function PANEL:PerformLayout()
  local h = self:GetTall()
  self.Button:SetPos( self.m_iIndent, ( h - 15 ) / 2 )
  self.Label:SetPos( self.m_iIndent + 21, 0 )
  self.Label:SetSize( max( 0, self:GetWide() - self.m_iIndent - 21 ), h )
end
function PANEL:SizeToContents()
  local w = self.Label:GetContentSize()
  self:SetSize( self.m_iIndent + 21 + w, 18 )
  P.InvalidateLayout( self )
end
derma.DefineControl( "DCheckBoxLabel", "a tick box with text", PANEL, "DPanel" )
function PANEL:Paint() end

-------------------------------------------------------------------- DFrame --

local FRAME = {}

function FRAME:Init()
  self.m_bDraggable, self.m_bSizable, self.m_bDeleteOnClose = true, false, true
  self.m_iMinWidth, self.m_iMinHeight = 50, 50
  self:SetSize( 300, 200 )
  self:DockPadding( 5, 29, 5, 5 )
  self.lblTitle = vgui.Create( "DLabel", self, "lblTitle" )
  self.lblTitle:SetFont( "DermaDefaultBold" )
  self.lblTitle:SetBright( true )
  self.lblTitle:SetText( "Window" )
  self.btnClose = vgui.Create( "DButton", self, "btnClose" )
  self.btnClose:SetText( "" )
  local frame = self
  function self.btnClose:DoClick() frame:Close() end
  function self.btnClose:Paint( w, h ) derma.SkinHook( "Paint", "WindowCloseButton", self, w, h ) end
  -- the title bar is not a docking area
  self.lblTitle.__dock, self.btnClose.__dock = NODOCK, NODOCK
end

function FRAME:SetTitle( title ) self.lblTitle:SetText( title ) end
function FRAME:GetTitle() return self.lblTitle:GetText() end
function FRAME:ShowCloseButton( show ) self.btnClose:SetVisible( show ) end
function FRAME:SetDraggable( b ) self.m_bDraggable = b end
function FRAME:GetDraggable() return self.m_bDraggable end
function FRAME:SetSizable( b ) self.m_bSizable = b end
function FRAME:GetSizable() return self.m_bSizable end
function FRAME:SetMinWidth( w ) self.m_iMinWidth = w end
function FRAME:SetMinHeight( h ) self.m_iMinHeight = h end
function FRAME:SetDeleteOnClose( b ) self.m_bDeleteOnClose = b end
function FRAME:GetDeleteOnClose() return self.m_bDeleteOnClose end
function FRAME:SetScreenLock() end
function FRAME:SetBackgroundBlur() end
function FRAME:SetIcon() end
function FRAME:SetPaintShadow() end
function FRAME:IsActive() return P.IsPopup( self ) and P.IsVisible( self ) end

function FRAME:PerformLayout()
  local w = self:GetWide()
  self.btnClose:SetPos( w - 27, 3 )
  self.btnClose:SetSize( 23, 19 )
  self.lblTitle:SetPos( 8, 3 )
  self.lblTitle:SetSize( w - 40, 20 )
end

function FRAME:Paint( w, h ) derma.SkinHook( "Paint", "Frame", self, w, h ) end

function FRAME:Close()
  self:SetVisible( false )
  if self.m_bDeleteOnClose then self:Remove() end
  self:OnClose()
end
function FRAME:OnClose() end

function FRAME:OnMousePressed( code )
  self:MoveToFront()
  if code ~= MOUSE_LEFT then return end
  local mx, my = input.GetCursorPos()
  local x, y = self:CursorPos()
  local w, h = self:GetSize()
  local px, py = self:GetPos()
  if self.m_bSizable and x > w - 18 and y > h - 18 then
    self.m_sizing = { mx - w, my - h }
  elseif self.m_bDraggable and y < 24 then
    self.m_dragging = { mx - px, my - py }
  else
    return
  end
  self:MouseCapture( true )
end

function FRAME:OnMouseReleased()
  self.m_dragging, self.m_sizing = nil, nil
  self:MouseCapture( false )
end

function FRAME:OnCursorMoved()
  local mx, my = input.GetCursorPos()
  if self.m_dragging then
    local sw, sh = surface.GetScreenSize()
    -- the title bar stays reachable
    self:SetPos( max( 40 - self:GetWide(), min( sw - 40, mx - self.m_dragging[ 1 ] ) ),
                 max( 0, min( sh - 20, my - self.m_dragging[ 2 ] ) ) )
  elseif self.m_sizing then
    self:SetSize( max( self.m_iMinWidth, mx - self.m_sizing[ 1 ] ), max( self.m_iMinHeight, my - self.m_sizing[ 2 ] ) )
    P.InvalidateLayout( self )
  elseif self.m_bSizable then
    local x, y = self:CursorPos()
    local corner = x > self:GetWide() - 18 and y > self:GetTall() - 18
    if corner ~= self.m_bCorner then
      self.m_bCorner = corner
      self:SetCursor( corner and "sizenwse" or "arrow" )
    end
  end
end

derma.DefineControl( "DFrame", "a window", FRAME, "Panel" )

-------------------------------------------------------------------- DImage --

PANEL = {}
function PANEL:Init() self.m_color = Color( 255, 255, 255, 255 ) self:SetMouseInputEnabled( false ) end

-- a material below materials/, without the extension. PNG files cannot be drawn
function PANEL:SetImage( path )
  self.m_strImage = path
  if not path or path == "" then self.m_iTexture = nil return end
  path = path:gsub( "\\", "/" ):gsub( "^materials/", "" ):gsub( "%.vmt$", "" ):gsub( "%.vtf$", "" ):gsub( "%.png$", "" )
  self.m_iTexture = surface.CreateNewTextureID()
  surface.DrawSetTextureFile( self.m_iTexture, path, 1, false )
end
function PANEL:GetImage() return self.m_strImage end
function PANEL:SetImageColor( color ) self.m_color = color end
function PANEL:GetImageColor() return self.m_color end
function PANEL:SetKeepAspect( b ) self.m_bKeepAspect = b end
function PANEL:SizeToContents()
  if self.m_iTexture then self:SetSize( surface.DrawGetTextureSize( self.m_iTexture ) ) end
end
function PANEL:Paint( w, h )
  if not self.m_iTexture then return end
  if self.m_bKeepAspect then
    local tw, th = surface.DrawGetTextureSize( self.m_iTexture )
    local scale = min( w / max( 1, tw ), h / max( 1, th ) )
    w, h = floor( tw * scale ), floor( th * scale )
  end
  surface.DrawSetTexture( self.m_iTexture )
  surface.DrawSetColor( self.m_color )
  surface.DrawTexturedRect( 0, 0, w, h )
end
derma.DefineControl( "DImage", "a material", PANEL, "Panel" )

----------------------------------------------------------------- DProgress --

PANEL = {}
function PANEL:Init() self.m_fFraction = 0 self:SetSize( 100, 16 ) end
function PANEL:SetFraction( f ) self.m_fFraction = max( 0, min( 1, tonumber( f ) or 0 ) ) end
function PANEL:GetFraction() return self.m_fFraction end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "Progress", self, w, h ) end
derma.DefineControl( "DProgress", "a progress bar", PANEL, "Panel" )
