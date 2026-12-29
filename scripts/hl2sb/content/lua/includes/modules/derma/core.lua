-- The core of the Derma library: fonts, drawing, the registry, docking and the
-- methods every Derma panel has. Follows Garry's Mod's public lua/derma and
-- lua/includes/extensions/client/panel (Facepunch, garrysmod repository).

local P = _R.Panel
local floor, max, min = math.floor, math.max, math.min

derma = derma or {}

NODOCK, FILL, LEFT, RIGHT, TOP, BOTTOM = 0, 1, 2, 3, 4, 5
TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP, TEXT_ALIGN_BOTTOM = 0, 1, 2, 3, 4

---------------------------------------------------------------------- fonts --

local fontData = {}
local fonts = {}
local FONTFLAG_ANTIALIAS = 16

function derma.CreateFont( name, data )
  fontData[ name ] = data
  fonts[ name ] = nil
end

local rawCreateFont

local function makeFont( data )
  local font = rawCreateFont()
  local flags = data.flags or 0
  if data.antialias ~= false then flags = bit.bor( flags, FONTFLAG_ANTIALIAS ) end
  local tall = max( 4, min( 128, floor( data.size or 13 ) ) )
  surface.SetFontGlyphSet( font, data.font or "Tahoma", tall, data.weight or 500,
                           data.blursize or 0, data.scanlines or 0, flags )
  return font
end

-- a font by name, or the font itself
function derma.GetFont( font )
  if type( font ) ~= "string" and font ~= nil then return font end
  local name = font or "DermaDefault"
  local found = fonts[ name ]
  if found == nil then
    found = makeFont( fontData[ name ] or fontData.DermaDefault )
    fonts[ name ] = found
  end
  return found
end

derma.CreateFont( "DermaDefault", { font = "Tahoma", size = 13 } )
derma.CreateFont( "DermaDefaultBold", { font = "Tahoma", size = 13, weight = 800 } )
derma.CreateFont( "DermaLarge", { font = "Verdana", size = 32 } )
derma.CreateFont( "DermaMono", { font = "Courier New", size = 15 } )
derma.CreateFont( "Default", { font = "Tahoma", size = 13 } )

-- surface.CreateFont( name, data ) as in Garry's Mod, surface.CreateFont() as
-- before
function derma.HookCreateFont()
  local create = surface.CreateFont
  rawCreateFont = create
  surface.CreateFont = function( name, data )
    if type( name ) == "string" and type( data ) == "table" then
      derma.CreateFont( name, data )
      return
    end
    return create()
  end
end
derma.HookCreateFont()

------------------------------------------------------------- surface, draw --

function ScrW() local w = surface.GetScreenSize() return w end
function ScrH() local _, h = surface.GetScreenSize() return h end

local textR, textG, textB, textA = 255, 255, 255, 255

if not surface.SetDrawColor then
  function surface.SetDrawColor( r, g, b, a )
    if g == nil then return surface.DrawSetColor( r ) end
    surface.DrawSetColor( r, g, b, a or 255 )
  end
  function surface.DrawRect( x, y, w, h ) surface.DrawFilledRect( x, y, x + w, y + h ) end
  function surface.SetTextColor( r, g, b, a )
    if g == nil then return surface.DrawSetTextColor( r ) end
    surface.DrawSetTextColor( r, g, b, a or 255 )
  end
  function surface.SetTextPos( x, y ) surface.DrawSetTextPos( x, y ) end
  function surface.SetFont( font ) surface.DrawSetTextFont( derma.GetFont( font ) ) end
  function surface.DrawText( text ) surface.DrawPrintText( tostring( text ) ) end
end

draw = draw or {}

local function textSize( font, text )
  local w, h = surface.GetTextSize( font, text )
  if text == "" then
    local _, t = surface.GetTextSize( font, "W" )
    return 0, t
  end
  return w, h
end

function draw.GetTextSize( text, font ) return textSize( derma.GetFont( font ), tostring( text ) ) end
function draw.GetFontHeight( font ) local _, h = textSize( derma.GetFont( font ), "W" ) return h end

local white = Color( 255, 255, 255, 255 )

function draw.SimpleText( text, font, x, y, color, xalign, yalign )
  text = tostring( text )
  font = derma.GetFont( font )
  x, y = x or 0, y or 0
  local w, h = textSize( font, text )
  if xalign == TEXT_ALIGN_CENTER then x = x - w / 2 elseif xalign == TEXT_ALIGN_RIGHT then x = x - w end
  if yalign == TEXT_ALIGN_CENTER then y = y - h / 2 elseif yalign == TEXT_ALIGN_BOTTOM then y = y - h end
  surface.DrawSetTextFont( font )
  surface.DrawSetTextColor( color or white )
  surface.DrawSetTextPos( floor( x ), floor( y ) )
  if text ~= "" then surface.DrawPrintText( text ) end
  return w, h
end

-- several lines; xalign aligns every line on its own
function draw.DrawText( text, font, x, y, color, xalign )
  local line = draw.GetFontHeight( font )
  local wide, tall = 0, 0
  for part in ( tostring( text ) .. "\n" ):gmatch( "([^\n]*)\n" ) do
    local w = draw.SimpleText( part, font, x or 0, ( y or 0 ) + tall, color, xalign )
    wide, tall = max( wide, w ), tall + line
  end
  return wide, tall
end

function draw.RoundedBox( radius, x, y, w, h, color )
  surface.DrawSetColor( color or white )
  x, y, w, h = floor( x ), floor( y ), floor( w ), floor( h )
  radius = max( 0, min( floor( radius ), floor( min( w, h ) / 2 ) ) )
  surface.DrawFilledRect( x, y + radius, x + w, y + h - radius )
  for i = 0, radius - 1 do
    local d = radius - i - 0.5
    local inset = floor( radius - math.sqrt( radius * radius - d * d ) + 0.5 )
    surface.DrawFilledRect( x + inset, y + i, x + w - inset, y + i + 1 )
    surface.DrawFilledRect( x + inset, y + h - i - 1, x + w - inset, y + h - i )
  end
end

----------------------------------------------------------------------- skin --

local skins = {}
local defaultSkin = "Default"

function derma.DefineSkin( name, description, skin )
  skin.Name, skin.Description = name, description
  skins[ name ] = skin
  if name ~= "Default" and skins.Default then setmetatable( skin, { __index = skins.Default } ) end
  return skin
end

function derma.GetDefaultSkin() return skins[ defaultSkin ] end
function derma.GetNamedSkin( name ) return skins[ name ] end

function derma.SkinHook( kind, name, panel, w, h )
  local skin = skins[ panel.m_strSkin or defaultSkin ] or skins.Default
  local paint = skin and skin[ kind .. name ]
  if paint then return paint( skin, panel, w, h ) end
end

------------------------------------------------------------------- registry --

local controls = {}
-- the classes made in C++, by the function in vgui that makes them
local natives = { Panel = "Panel", EditablePanel = "Panel", TextEntry = "TextEntry", RichText = "RichText" }

-- the base table of all Derma panels
local META = {}
derma.PanelMethods = META

function vgui.Register( name, tbl, base )
  if type( name ) ~= "string" or type( tbl ) ~= "table" then
    error( "vgui.Register( name, table, base )", 2 )
  end
  base = base or "Panel"
  tbl.ClassName, tbl.Base = name, base
  controls[ name ] = tbl
  return tbl
end

function vgui.GetControlTable( name ) return controls[ name ] end

function derma.DefineControl( name, description, tbl, base )
  tbl.Description = description
  return vgui.Register( name, tbl, base )
end

local function construct( name, parent, panelName )
  -- the chain of registered tables down to a C++ class
  local chain, class = {}, name
  while controls[ class ] do
    if #chain > 32 then error( "panel class \"" .. name .. "\" is its own base", 3 ) end
    chain[ #chain + 1 ] = controls[ class ]
    local base = controls[ class ].Base
    if base == class then break end
    class = base
  end
  local native = natives[ class ]
  if not native then error( "panel class \"" .. name .. "\" has the unknown base \"" .. tostring( class ) .. "\"", 3 ) end

  local panel = vgui[ native ]( parent, panelName or name )
  -- a panel is not laid out before it has its scheme
  P.MakeReadyForUse( panel )
  local ref = panel:GetRefTable()
  for k, v in pairs( META ) do ref[ k ] = v end
  for i = #chain, 1, -1 do
    for k, v in pairs( chain[ i ] ) do ref[ k ] = v end
    ref.BaseClass = chain[ i + 1 ] or META
  end
  ref.ClassName = name
  ref.__derma = true
  ref.__margin = { 0, 0, 0, 0 }
  ref.__padding = { 0, 0, 0, 0 }
  ref.__dock = NODOCK
  if native == "Panel" then
    P.SetDerma( panel, true )
    P.SetPaintBackgroundEnabled( panel, false )
    P.SetPaintBorderEnabled( panel, false )
  end
  P.SetSize( panel, 64, 24 )
  -- the bases first
  local done = {}
  for i = #chain, 1, -1 do
    local init = rawget( chain[ i ], "Init" )
    if init and not done[ init ] then
      done[ init ] = true
      init( panel )
    end
  end
  return panel
end

function vgui.Create( class, parent, name )
  if parent ~= nil and parent.__canvas then parent = parent.__canvas end
  local panel
  if controls[ class ] then
    panel = construct( class, parent, name )
  elseif class == "Frame" or class == "PropertyDialog" or class == "PropertyPage" then
    panel = vgui[ class ]( parent, name or class )
  elseif natives[ class ] then
    panel = vgui[ class ]( parent, name or class )
  else
    -- Garry's Mod returns nil for a class that does not exist
    print( "vgui.Create: there is no panel class \"" .. tostring( class ) .. "\"" )
    return nil
  end
  if parent ~= nil then P.InvalidateLayout( parent ) end
  return panel
end

-- IsValid for panels too
local isValidEntity = IsValid
function IsValid( object )
  if type( object ) == "panel" then
    return object ~= INVALID_PANEL and not ( object.__derma and object.__removed )
  end
  if type( object ) == "table" and type( object.IsValid ) == "function" then return object:IsValid() and true or false end
  return isValidEntity( object )
end

------------------------------------------------------------- panel methods --

local function scripted( panel )
  -- panels of the game have no script values
  local ok, derived = pcall( function() return panel.__derma end )
  return ok and derived
end

local function parentOf( panel )
  local parent = P.GetParent( panel )
  if parent ~= INVALID_PANEL and scripted( parent ) then return parent end
end

local function invalidateParent( panel )
  local parent = parentOf( panel )
  if parent then P.InvalidateLayout( parent ) end
end

function META:IsValid() return not self.__removed end

function META:GetChildren()
  local children = {}
  for i = 0, P.GetChildCount( self ) - 1 do
    local child = P.GetChild( self, i )
    if child ~= INVALID_PANEL and not ( scripted( child ) and child.__removed ) then
      children[ #children + 1 ] = child
    end
  end
  return children
end

function META:ChildCount() return #self:GetChildren() end
function META:GetChildrenCount() return #self:GetChildren() end

local function markRemoved( panel )
  if not scripted( panel ) or panel.__removed then return end
  panel.__removed = true
  for _, child in ipairs( META.GetChildren( panel ) ) do markRemoved( child ) end
  if panel.OnRemove then panel:OnRemove() end
end

function META:Remove()
  if self.__removed then return end
  local parent = parentOf( self )
  markRemoved( self )
  P.SetVisible( self, false )
  P.MarkForDeletion( self )
  if parent then P.InvalidateLayout( parent ) end
end

function META:Clear()
  for _, child in ipairs( self:GetChildren() ) do
    if child.__derma then child:Remove() end
  end
end

function META:Add( class )
  if type( class ) == "string" then return vgui.Create( class, self ) end
  class:SetParent( self )
  return class
end

function META:SetParent( parent )
  if parent and parent.__canvas then parent = parent.__canvas end
  invalidateParent( self )
  P.SetParent( self, parent or VGui_GetClientLuaRootPanel() )
  invalidateParent( self )
end

function META:SetSize( w, h )
  P.SetSize( self, floor( w ), floor( h ) )
  if self.__dock ~= NODOCK then invalidateParent( self ) end
end
function META:SetWide( w )
  P.SetWide( self, floor( w ) )
  if self.__dock ~= NODOCK then invalidateParent( self ) end
end
function META:SetTall( h )
  P.SetTall( self, floor( h ) )
  if self.__dock ~= NODOCK then invalidateParent( self ) end
end
function META:SetWidth( w ) self:SetWide( w ) end
function META:SetHeight( h ) self:SetTall( h ) end
function META:SetPos( x, y ) P.SetPos( self, floor( x ), floor( y ) ) end
function META:SetX( x ) local _, y = self:GetPos() self:SetPos( x, y ) end
function META:SetY( y ) local x = self:GetPos() self:SetPos( x, y ) end
function META:GetX() local x = self:GetPos() return x end
function META:GetY() local _, y = self:GetPos() return y end
function META:SetBounds( x, y, w, h ) self:SetPos( x, y ) self:SetSize( w, h ) end
function META:StretchToParent( l, t, r, b )
  local w, h = P.GetSize( P.GetParent( self ) )
  self:SetBounds( l or 0, t or 0, w - ( l or 0 ) - ( r or 0 ), h - ( t or 0 ) - ( b or 0 ) )
end

function META:SetVisible( visible )
  visible = visible and true or false
  if visible == P.IsVisible( self ) then return end
  P.SetVisible( self, visible )
  invalidateParent( self )
  if visible then P.InvalidateLayout( self ) end
end
function META:Show() self:SetVisible( true ) end
function META:Hide() self:SetVisible( false ) end
function META:ToggleVisible() self:SetVisible( not P.IsVisible( self ) ) end

function META:SetEnabled( enabled )
  self.__disabled = not enabled
  P.SetEnabled( self, enabled and true or false )
end
function META:SetDisabled( disabled ) self:SetEnabled( not disabled ) end
function META:IsEnabled() return not self.__disabled end
function META:GetDisabled() return self.__disabled and true or false end

function META:SetKeyboardInputEnabled( b ) P.SetKeyBoardInputEnabled( self, b and true or false ) end
function META:SetKeyBoardInputEnabled( b ) P.SetKeyBoardInputEnabled( self, b and true or false ) end
function META:SetMouseInputEnabled( b ) P.SetMouseInputEnabled( self, b and true or false ) end

function META:MakePopup()
  P.MakePopup( self )
  P.MoveToFront( self )
  P.RequestFocus( self )
end

function META:SetPaintBackground( b ) self.m_bPaintBackground = b and true or false end
function META:SetDrawBackground( b ) self:SetPaintBackground( b ) end
function META:SetPaintBorder( b ) end
function META:SetBackgroundColor( color ) self.m_bgColor = color end
function META:SetSkin( name ) self.m_strSkin = name end
function META:NoClipping() end

function META:CursorPos()
  local x, y = input.GetCursorPos()
  return P.ScreenToLocal( self, x, y )
end

local function hoveredOver( panel )
  local x, y = META.CursorPos( panel )
  local w, h = P.GetSize( panel )
  return x >= 0 and y >= 0 and x < w and y < h
end

function META:IsHovered() return self.Hovered and true or false end
function META:IsCursorInside() return hoveredOver( self ) end

function META:Center()
  local parent = P.GetParent( self )
  local pw, ph = P.GetSize( parent )
  local w, h = P.GetSize( self )
  self:SetPos( ( pw - w ) / 2, ( ph - h ) / 2 )
end
function META:CenterHorizontal( f )
  local pw = P.GetSize( P.GetParent( self ) )
  local _, y = P.GetPos( self )
  self:SetPos( pw * ( f or 0.5 ) - self:GetWide() / 2, y )
end
function META:CenterVertical( f )
  local _, ph = P.GetSize( P.GetParent( self ) )
  local x = P.GetPos( self )
  self:SetPos( x, ph * ( f or 0.5 ) - self:GetTall() / 2 )
end

-------------------------------------------------------------------- docking --

function META:Dock( side )
  if side == self.__dock then return end
  self.__dock = side or NODOCK
  invalidateParent( self )
end
function META:GetDock() return self.__dock end
function META:DockMargin( l, t, r, b )
  self.__margin = { l or 0, t or 0, r or 0, b or 0 }
  invalidateParent( self )
end
function META:DockPadding( l, t, r, b )
  self.__padding = { l or 0, t or 0, r or 0, b or 0 }
  P.InvalidateLayout( self )
end
function META:GetDockMargin() return unpack( self.__margin ) end
function META:GetDockPadding() return unpack( self.__padding ) end

-- called by C++ before PerformLayout
function META:DermaLayout()
  local w, h = P.GetSize( self )
  local pad = self.__padding
  local x, y, x2, y2 = pad[ 1 ], pad[ 2 ], w - pad[ 3 ], h - pad[ 4 ]
  local fill = {}
  for _, child in ipairs( META.GetChildren( self ) ) do
    local side = scripted( child ) and child.__dock
    if side and side ~= NODOCK and P.IsVisible( child ) then
      local m = child.__margin
      local cw, ch = P.GetSize( child )
      if side == TOP then
        P.SetBounds( child, x + m[ 1 ], y + m[ 2 ], max( 0, x2 - x - m[ 1 ] - m[ 3 ] ), ch )
        y = y + m[ 2 ] + ch + m[ 4 ]
      elseif side == BOTTOM then
        P.SetBounds( child, x + m[ 1 ], y2 - m[ 4 ] - ch, max( 0, x2 - x - m[ 1 ] - m[ 3 ] ), ch )
        y2 = y2 - m[ 2 ] - ch - m[ 4 ]
      elseif side == LEFT then
        P.SetBounds( child, x + m[ 1 ], y + m[ 2 ], cw, max( 0, y2 - y - m[ 2 ] - m[ 4 ] ) )
        x = x + m[ 1 ] + cw + m[ 3 ]
      elseif side == RIGHT then
        P.SetBounds( child, x2 - m[ 3 ] - cw, y + m[ 2 ], cw, max( 0, y2 - y - m[ 2 ] - m[ 4 ] ) )
        x2 = x2 - m[ 1 ] - cw - m[ 3 ]
      else
        fill[ #fill + 1 ] = child
      end
    end
  end
  for _, child in ipairs( fill ) do
    local m = child.__margin
    P.SetBounds( child, x + m[ 1 ], y + m[ 2 ], max( 0, x2 - x - m[ 1 ] - m[ 3 ] ), max( 0, y2 - y - m[ 2 ] - m[ 4 ] ) )
  end
end

local function layoutNow( panel, depth )
  P.InvalidateLayout( panel, true )
  if depth > 16 then return end
  for _, child in ipairs( META.GetChildren( panel ) ) do
    if scripted( child ) then layoutNow( child, depth + 1 ) end
  end
end

function META:InvalidateLayout( now )
  if now then layoutNow( self, 0 ) else P.InvalidateLayout( self ) end
end
function META:InvalidateParent( now )
  local parent = parentOf( self )
  if parent then parent:InvalidateLayout( now ) end
end
function META:InvalidateChildren()
  for _, child in ipairs( self:GetChildren() ) do P.InvalidateLayout( child ) end
end

-- the size the children take up
function META:ChildrenSize()
  local w, h = 0, 0
  for _, child in ipairs( self:GetChildren() ) do
    if P.IsVisible( child ) then
      local x, y = P.GetPos( child )
      local cw, ch = P.GetSize( child )
      local m = scripted( child ) and child.__margin or { 0, 0, 0, 0 }
      w, h = max( w, x + cw + m[ 3 ] ), max( h, y + ch + m[ 4 ] )
    end
  end
  return w, h
end

function META:SizeToChildren( sizeW, sizeH )
  layoutNow( self, 0 )
  local w, h = self:ChildrenSize()
  w, h = w + self.__padding[ 3 ], h + self.__padding[ 4 ]
  local ow, oh = P.GetSize( self )
  self:SetSize( sizeW and w or ow, sizeH and h or oh )
end

--------------------------------------------------------------------- events --

-- C++ calls these; the Derma names are Think, OnMousePressed and so on
function META:OnThink()
  if self.DermaThink then self:DermaThink() end
  if self.Think then self:Think() end
end
function META:OnCursorEntered() self.Hovered = true end
function META:OnCursorExited() self.Hovered = false end
function META:OnSizeChanged( w, h ) end

