-- DTextEntry, RichText, DSlider and DNumSlider. After Garry's Mod's public
-- lua/vgui (Facepunch, garrysmod repository).

local P = _R.Panel
local floor, max, min = math.floor, math.max, math.min

---------------------------------------------------------------- DTextEntry --
-- the editing itself is the engine's TextEntry, see vgui.TextEntry

local PANEL = {}
local function T() return _R.TextEntry end

function PANEL:Init()
  self.m_strFont = "DermaDefault"
  T().SetFont( self, derma.GetFont( self.m_strFont ) )
  T().SetEditable( self, true )
  T().SetTextColor( self, Color( 20, 20, 20, 255 ) )
  T().SetBackgroundColor( self, Color( 255, 255, 255, 255 ) )
  local skin = derma.GetDefaultSkin()
  T().SetSelectionColors( self, skin.colBright, skin.colSelected )
  self:SetSize( 120, 22 )
end

function PANEL:SetFont( font )
  self.m_strFont = font
  T().SetFont( self, derma.GetFont( font ) )
end
function PANEL:GetFont() return self.m_strFont end
-- the engine draws the background, so the method of every panel is not enough
function PANEL:SetBackgroundColor( color ) T().SetBackgroundColor( self, color ) end

function PANEL:SetMultiline( multi )
  T().SetMultiline( self, multi and true or false )
  T().SetCatchEnterKey( self, multi and true or false )
  T().SetVerticalScrollbar( self, multi and true or false )
end
function PANEL:SetVerticalScrollbarEnabled( b ) T().SetVerticalScrollbar( self, b and true or false ) end

function PANEL:SetValue( value )
  value = tostring( value )
  if T().GetText( self ) == value then return end
  local caret = T().GetCaretPos( self )
  T().SetText( self, value )
  T().SetCaretPos( self, caret )
  self:OnValueChange( value )
end
function PANEL:GetValue() return T().GetText( self ) end
function PANEL:GetInt() local v = tonumber( self:GetValue() ) return v and floor( v + 0.5 ) end
function PANEL:GetFloat() return tonumber( self:GetValue() ) end

function PANEL:SetPlaceholderText( text ) self.m_strPlaceholder = text end
function PANEL:GetPlaceholderText() return self.m_strPlaceholder end
function PANEL:SetPlaceholderColor( color ) self.m_placeholderColor = color end
function PANEL:SetUpdateOnType( b ) self.m_bUpdateOnType = b end
function PANEL:GetUpdateOnType() return self.m_bUpdateOnType end
function PANEL:IsEditing() return self:HasFocus() end
function PANEL:SetPaintBackground( b ) self.m_bPaintBackground = b end

function PANEL:UpdateValue()
  local value = self:GetValue()
  if value == self.m_strLast then return end
  self.m_strLast = value
  self:OnValueChange( value )
end

-- C++ calls OnTextChanged, OnEnter, OnGetFocus, OnLoseFocus
function PANEL:OnTextChanged()
  if self.m_bUpdateOnType then self:UpdateValue() end
  self:OnChange()
end
function PANEL:OnChange() end
function PANEL:OnValueChange( value ) end
function PANEL:OnEnter() self:UpdateValue() end
function PANEL:OnGetFocus() end
function PANEL:OnLoseFocus() self:UpdateValue() end

function PANEL:Paint( w, h )
  if self.m_strPlaceholder and T().GetTextLength( self ) == 0 then
    local y = T().IsMultiline( self ) and 2 or h / 2
    draw.SimpleText( self.m_strPlaceholder, self.m_strFont, 4, y,
                     self.m_placeholderColor or Color( 130, 130, 130, 255 ), TEXT_ALIGN_LEFT,
                     T().IsMultiline( self ) and TEXT_ALIGN_TOP or TEXT_ALIGN_CENTER )
  end
  derma.SkinHook( "Paint", "TextEntry", self, w, h )
end

derma.DefineControl( "DTextEntry", "a text field", PANEL, "TextEntry" )

------------------------------------------------------------------ RichText --
-- a log to read: AppendText, InsertColorChange( r, g, b, a ), GotoTextEnd

PANEL = {}
local function R() return _R.RichText end
function PANEL:Init()
  R().SetVerticalScrollbar( self, true )
  R().SetFont( self, derma.GetFont( "DermaDefault" ) )
  R().SetBackgroundColor( self, Color( 255, 255, 255, 255 ) )
  R().SetTextColor( self, Color( 20, 20, 20, 255 ) )
  R().InsertColorChange( self, Color( 20, 20, 20, 255 ) )
  self:SetSize( 120, 100 )
end
function PANEL:SetFont( font ) R().SetFont( self, derma.GetFont( font ) ) end
function PANEL:SetFontInternal( font ) self:SetFont( font ) end
function PANEL:SetBackgroundColor( color ) R().SetBackgroundColor( self, color ) end
function PANEL:InsertColorChange( r, g, b, a )
  R().InsertColorChange( self, g and Color( r, g, b, a or 255 ) or r )
end
function PANEL:SetText( text )
  R().SetText( self, "" )
  R().InsertColorChange( self, Color( 20, 20, 20, 255 ) )
  R().AppendText( self, tostring( text ) )
end
derma.DefineControl( "RichText", "coloured text to read", PANEL, "RichText" )

------------------------------------------------------------------- DSlider --

local KNOB = {}
function KNOB:Paint( w, h ) derma.SkinHook( "Paint", "SliderKnob", self, w, h ) end
function KNOB:OnMousePressed( code )
  if code ~= MOUSE_LEFT then return end
  local slider = self:GetParent()
  slider:OnMousePressed( code )
end
derma.DefineControl( "DSliderKnob", "", KNOB, "Panel" )

PANEL = {}
function PANEL:Init()
  self.m_fSlideX = 0
  self.Knob = vgui.Create( "DSliderKnob", self )
  self.Knob:SetSize( 11, 17 )
  self.Knob:SetCursor( "hand" )
  self:SetSize( 120, 20 )
end
function PANEL:GetSlideX() return self.m_fSlideX end
function PANEL:SetSlideX( f )
  self.m_fSlideX = max( 0, min( 1, f ) )
  P.InvalidateLayout( self )
end
function PANEL:IsEditing() return self.Dragging and true or false end
function PANEL:PerformLayout( w, h )
  local kw, kh = self.Knob:GetSize()
  self.Knob:SetPos( floor( self.m_fSlideX * ( w - kw ) ), floor( ( h - kh ) / 2 ) )
end
local function follow( self )
  local x = self:CursorPos()
  local kw = self.Knob:GetWide()
  local f = max( 0, min( 1, ( x - kw / 2 ) / max( 1, self:GetWide() - kw ) ) )
  if f ~= self.m_fSlideX then
    self:SetSlideX( f )
    self:OnValueChanged( self.m_fSlideX )
  end
end
function PANEL:OnMousePressed( code )
  if code ~= MOUSE_LEFT or self.__disabled then return end
  self.Dragging, self.Knob.Depressed = true, true
  self:MouseCapture( true )
  follow( self )
end
function PANEL:OnMouseReleased()
  self.Dragging, self.Knob.Depressed = false, false
  self:MouseCapture( false )
end
function PANEL:OnCursorMoved() if self.Dragging then follow( self ) end end
function PANEL:OnValueChanged( fraction ) end
function PANEL:Paint( w, h ) derma.SkinHook( "Paint", "Slider", self, w, h ) end
derma.DefineControl( "DSlider", "a slider from 0 to 1", PANEL, "Panel" )

---------------------------------------------------------------- DNumSlider --

PANEL = {}
function PANEL:Init()
  self.m_fMin, self.m_fMax, self.m_iDecimals, self.m_fValue = 0, 1, 2, 0
  self:SetSize( 220, 24 )
  self.Label = vgui.Create( "DLabel", self )
  self.TextArea = vgui.Create( "DTextEntry", self )
  self.Slider = vgui.Create( "DSlider", self )
  local me = self
  function self.Slider:OnValueChanged( f ) me:SetValue( me.m_fMin + f * ( me.m_fMax - me.m_fMin ) ) end
  function self.TextArea:OnValueChange( text )
    local v = tonumber( text )
    if v then me:SetValue( v ) end
  end
  self:ShowValue()
end
function PANEL:SetText( text ) self.Label:SetText( text ) end
function PANEL:GetText() return self.Label:GetText() end
function PANEL:SetDark( b ) self.Label:SetDark( b ) end
function PANEL:SetMin( v ) self.m_fMin = v self:SetValue( self.m_fValue ) self:ShowValue() end
function PANEL:SetMax( v ) self.m_fMax = v self:SetValue( self.m_fValue ) self:ShowValue() end
function PANEL:GetMin() return self.m_fMin end
function PANEL:GetMax() return self.m_fMax end
function PANEL:SetMinMax( lo, hi ) self.m_fMin, self.m_fMax = lo, hi self:SetValue( self.m_fValue ) self:ShowValue() end
function PANEL:SetDecimals( d ) self.m_iDecimals = max( 0, min( 6, floor( d ) ) ) self:ShowValue() end
function PANEL:GetDecimals() return self.m_iDecimals end
function PANEL:GetValue() return self.m_fValue end
function PANEL:ShowValue()
  local range = self.m_fMax - self.m_fMin
  self.Slider:SetSlideX( range ~= 0 and ( self.m_fValue - self.m_fMin ) / range or 0 )
  _R.TextEntry.SetText( self.TextArea, string.format( "%." .. self.m_iDecimals .. "f", self.m_fValue ) )
end
function PANEL:SetValue( v )
  v = max( self.m_fMin, min( self.m_fMax, tonumber( v ) or self.m_fMin ) )
  local scale = 10 ^ self.m_iDecimals
  v = floor( v * scale + 0.5 ) / scale
  local changed = v ~= self.m_fValue
  self.m_fValue = v
  self:ShowValue()
  if changed then self:OnValueChanged( v ) end
end
function PANEL:OnValueChanged( value ) end
function PANEL:PerformLayout( w, h )
  local label = floor( w * 0.4 )
  self.Label:SetPos( 0, 0 )
  self.Label:SetSize( label, h )
  self.TextArea:SetPos( w - 46, floor( ( h - 20 ) / 2 ) )
  self.TextArea:SetSize( 46, 20 )
  self.Slider:SetPos( label, 0 )
  self.Slider:SetSize( max( 0, w - label - 50 ), h )
end
derma.DefineControl( "DNumSlider", "a slider with a label and a number", PANEL, "Panel" )
