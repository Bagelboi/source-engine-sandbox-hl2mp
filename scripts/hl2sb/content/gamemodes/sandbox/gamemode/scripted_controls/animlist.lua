-- The list of an animated thing's animations, shown when the animation tool
-- picks one. The names are read from the client's own model.

require( "vgui" )
require( "surface" )
require( "engine" )
require( "hook" )

local ScreenWidth = UTIL.ScreenWidth
local ScreenHeight = UTIL.ScreenHeight

local ROWS = 11
local PER_PAGE = ROWS * 2
local BUTTONS = 48
local LAYERS = 16

SBAnim = SBAnim or { serial = 0, layer = 0, page = 1, filter = 1 }

local function has( name, ... )
  for _, word in ipairs( { ... } ) do
    if ( name:find( word, 1, true ) ) then return true end
  end
  return false
end

SBAnim.filters = {
  { "All", function() return true end },
  { "Gestures", function( s, name ) return s.gesture or has( name, "gesture" ) end },
  { "Idle", function( s, name ) return has( name, "idle" ) end },
  { "Walk / run", function( s, name ) return has( name, "walk", "run", "sprint" ) end },
  { "Attack", function( s, name ) return has( name, "attack", "shoot", "fire", "swing", "melee", "throw", "range" ) end },
  { "Sit / crouch", function( s, name ) return has( name, "sit", "crouch", "lean" ) end },
}

-- the sequences the filter lets through, as { index, name, gesture }
function SBAnim.Visible( list, filter )
  local out = {}
  local test = SBAnim.filters[ filter ][ 2 ]
  for i, s in ipairs( list or {} ) do
    if ( test( s, s.name:lower() ) ) then
      out[ #out + 1 ] = { index = i - 1, name = s.name, gesture = s.gesture }
    end
  end
  return out
end

local CAnimList = {}

function CAnimList:Init()
  self:SetProportional( false )
  self:SetAutoDelete( false )
  self:SetVisible( false )
  self.buttons = {}
  self.actions = {}
  self.used = 0
end

function CAnimList:ApplySchemeSettings( pScheme )
  self:SetBgColor( Color( 16, 18, 22, 230 ) )
end

-- x, y, w, h in a 480 high layout inside the panel
function CAnimList:Button( text, x, y, w, h, action )
  self.used = self.used + 1
  local i = self.used
  if ( i > BUTTONS ) then return end
  local b = self.buttons[ i ]
  if ( not b ) then
    b = vgui.Button( self, "an" .. i, "", self, "b" .. i )
    -- a new panel copies this from its parent, and the closed panel has it off
    b:SetMouseInputEnabled( true )
    self.buttons[ i ] = b
  end
  local s = ScreenHeight() / 480
  b:SetBounds( math.floor( x * s ), math.floor( y * s ), math.floor( w * s ) - 2, math.floor( h * s ) - 2 )
  b:SetText( text )
  b:SetVisible( true )
  self.actions[ "b" .. i ] = action
  return b
end

function CAnimList:OnCommand( command )
  local action = self.actions[ command ]
  if ( action ) then
    action()
    if ( self:IsVisible() ) then self:Update() end
  end
end

function SBAnim.Play( sequence )
  SBAnim.layers[ SBAnim.layer + 1 ] = sequence
  engine.RequestSandbox( "anim", tostring( SBAnim.entity ), tostring( SBAnim.layer ), tostring( sequence ) )
end

function SBAnim.StopAll()
  for i = 1, LAYERS do SBAnim.layers[ i ] = -1 end
  engine.RequestSandbox( "animstop", tostring( SBAnim.entity ) )
end

function CAnimList:Update()
  self.used = 0
  self.actions = {}
  local list = SBAnim.list or {}
  local layer = SBAnim.layer
  local playing = SBAnim.layers[ layer + 1 ]

  self:Button( "<", 4, 28, 28, 26, function() SBAnim.layer = ( layer - 1 ) % LAYERS end )
  self:Button( "Layer " .. layer .. ( layer == 0 and " (base)" or " (gesture)" ), 32, 28, 140, 26,
               function() SBAnim.layer = ( layer + 1 ) % LAYERS end )
  self:Button( ">", 172, 28, 28, 26, function() SBAnim.layer = ( layer + 1 ) % LAYERS end )
  self:Button( "Close", 236, 28, 60, 26, function() SBAnim.Close() end )

  self:Button( "Show: " .. SBAnim.filters[ SBAnim.filter ][ 1 ], 4, 56, 132, 26, function()
    SBAnim.filter = SBAnim.filter % #SBAnim.filters + 1
    SBAnim.page = 1
  end )
  self:Button( "Stop layer", 136, 56, 80, 26, function() SBAnim.Play( -1 ) end )
  self:Button( "Stop all", 216, 56, 80, 26, function() SBAnim.StopAll() end )

  local shown = SBAnim.Visible( list, SBAnim.filter )
  local pages = math.max( 1, math.ceil( #shown / PER_PAGE ) )
  SBAnim.pages = pages
  SBAnim.page = math.min( math.max( SBAnim.page, 1 ), pages )
  local first = ( SBAnim.page - 1 ) * PER_PAGE
  for n = 1, PER_PAGE do
    local e = shown[ first + n ]
    if ( e ) then
      local col, row = ( n - 1 ) % 2, math.floor( ( n - 1 ) / 2 )
      local text = ( e.index == playing and "> " or "" ) .. e.name
      self:Button( text, 4 + col * 146, 112 + row * 28, 146, 28, function() SBAnim.Play( e.index ) end )
    end
  end
  local y = 112 + ROWS * 28 + 4
  self:Button( "< Prev", 4, y, 90, 26, function() SBAnim.page = SBAnim.page - 1 end )
  self:Button( "Page " .. SBAnim.page .. "/" .. pages, 100, y, 100, 26, function() end )
  self:Button( "Next >", 206, y, 90, 26, function() SBAnim.page = SBAnim.page + 1 end )

  for i = self.used + 1, #self.buttons do
    self.buttons[ i ]:SetVisible( false )
  end
end

function CAnimList:OnMouseWheeled( delta )
  SBAnim.page = SBAnim.page - delta
  self:Update()
end

local function playingName( index )
  local s = index and SBAnim.list and SBAnim.list[ index + 1 ]
  return s and s.name or "nothing"
end

function CAnimList:Paint()
  if ( not SBAnim.font ) then return end
  local s = ScreenHeight() / 480
  surface.DrawSetTextFont( SBAnim.font )
  surface.DrawSetTextColor( 255, 255, 255, 255 )
  surface.DrawSetTextPos( math.floor( 6 * s ), math.floor( 8 * s ) )
  surface.DrawPrintText( SBAnim.title or "" )
  surface.DrawSetTextColor( 255, 180, 60, 255 )
  surface.DrawSetTextPos( math.floor( 6 * s ), math.floor( 90 * s ) )
  surface.DrawPrintText( "On this layer: " .. playingName( SBAnim.layers and SBAnim.layers[ SBAnim.layer + 1 ] ) )
end

vgui.register( CAnimList, "CAnimList", "Panel" )

function SBAnim.Create( parent )
  SBAnim.panel = vgui.CAnimList( parent, "animlist" )
  SBAnim.font = surface.CreateFont()
  surface.SetFontGlyphSet( SBAnim.font, "Verdana", math.floor( 12 * ScreenHeight() / 480 ), 600, 0, 0, 16 )
end

function SBAnim.Open()
  local panel = SBAnim.panel
  if ( not panel ) then return end
  local s = ScreenHeight() / 480
  local wide, tall = math.floor( 300 * s ), math.floor( 450 * s )
  panel:SetBounds( ScreenWidth() - wide - math.floor( 4 * s ), math.floor( 15 * s ), wide, tall )
  panel:SetMouseInputEnabled( true )
  panel:SetVisible( true )
  panel:MakePopup()
  -- the keys stay with the game
  panel:SetKeyBoardInputEnabled( false )
  panel:Update()
end

function SBAnim.Close()
  local panel = SBAnim.panel
  if ( not panel ) then return end
  panel:SetVisible( false )
  panel:SetMouseInputEnabled( false )
end

-- the server names a new thing with the tool: open once its model is here
function SBAnim.Think()
  local entity, serial, layers = sbox.AnimTarget()
  if ( serial ~= SBAnim.serial ) then
    local model, list = sbox.Sequences( entity )
    if ( not model ) then return end
    SBAnim.serial = serial
    if ( entity ~= SBAnim.entity or model ~= SBAnim.model ) then SBAnim.layer, SBAnim.page = 0, 1 end
    SBAnim.entity, SBAnim.model, SBAnim.list, SBAnim.layers = entity, model, list, layers
    SBAnim.title = model:gsub( "^models/", "" ):gsub( "%.mdl$", "" ) .. "  (" .. #list .. ")"
    SBAnim.Open()
  elseif ( SBAnim.panel and SBAnim.panel:IsVisible() ) then
    local ply = _R.CBasePlayer.GetLocalPlayer()
    -- gone, dead, or the spawn menu is wanted
    if ( not sbox.Sequences( SBAnim.entity ) or not IsValid( ply ) or not ply:IsAlive()
         or ( gBuildMenuInterface and gBuildMenuInterface:IsVisible() ) ) then
      SBAnim.Close()
    end
  end
end
