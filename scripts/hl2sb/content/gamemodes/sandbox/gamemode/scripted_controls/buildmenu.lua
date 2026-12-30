--========= Copyleft © 2010, Team Sandbox, Some rights reserved. ============--
--
-- Purpose: the spawn menu. Hold the menu key (+buildmenu).
--
--===========================================================================--

require( "vgui" )
require( "surface" )
require( "engine" )
require( "input" )

local ScreenWidth = UTIL.ScreenWidth
local ScreenHeight = UTIL.ScreenHeight

-- what is selected in the menu, kept while the menu is closed
SBMenu = SBMenu or { tab = "prop", page = 1, npcweapon = "default", tool = "weld", settings = {} }

local TABS = {
  { id = "prop", name = "Props" }, { id = "ragdoll", name = "Ragdolls" }, { id = "npc", name = "NPCs" },
  { id = "weapon", name = "Weapons" }, { id = "sent", name = "Entities" }, { id = "saves", name = "Saves" }, { id = "tools", name = "Tools" },
}
SBMenu.tabs = TABS

local COLUMNS, ROWS = 3, 10
local BUTTONS = 128

local CBuildMenu = {
	m_hFonts = {},
	m_lastx = nil,
	m_lasty = nil,
}

local function Send( ... )
  engine.RequestSandbox( ... )
end
SBMenu.Send = Send

-------------------------------------------------------------------------------
-- Purpose: Constructor
-------------------------------------------------------------------------------
function CBuildMenu:Init(pViewPort)
	self:SetProportional(false);
	self:SetBounds( 0, 0, ScreenWidth(), ScreenHeight() );
	self:SetAutoDelete( false );
	self.m_pViewPort = pViewPort;
	self:SetVisible( false )

	self.buttons = {}
	self.actions = {}
	self.used = 0
end

function CBuildMenu:ApplySchemeSettings( pScheme )
	self:SetBgColor( Color( 16, 18, 22, 225 ) );
end

-- Puts a button at x, y, w, h of a 640x480 layout in the middle of the screen.
-- Buttons are kept and used again: nothing is made while pages are turned.
function CBuildMenu:Button( text, x, y, w, h, action, selected )
  self.used = self.used + 1
  local i = self.used
  if ( i > BUTTONS ) then return end
  local b = self.buttons[ i ]
  if ( not b ) then
    b = vgui.Button( self, "sb" .. i, "", self, "b" .. i )
    -- a new panel copies this from its parent, and the closed menu has it off
    b:SetMouseInputEnabled( true )
    self.buttons[ i ] = b
  end
  local s = ScreenHeight() / 480
  local left = math.floor( ( ScreenWidth() - 640 * s ) / 2 )
  b:SetBounds( left + math.floor( x * s ), math.floor( y * s ), math.floor( w * s ) - 2, math.floor( h * s ) - 2 )
  -- the scheme decides a button's colours: the selected one is marked in words
  b:SetText( selected and ( "> " .. text .. " <" ) or text )
  b:SetVisible( true )
  -- the icon pages switch these off
  b:SetPaintBackgroundEnabled( true )
  b:SetPaintBorderEnabled( true )
  self.actions[ "b" .. i ] = action
  return b
end

function CBuildMenu:OnCommand( command )
  local action = self.actions[ command ]
  if ( action ) then
    action()
    self:Update()
  end
end

-- the pictures of NPCs and weapons; props and ragdolls have their own model
local function mdl( name ) return "models/" .. name .. ".mdl" end
local ICONMODELS = {
  npc = {
    citizen = mdl( "humans/group01/male_07" ), rebel = mdl( "humans/group03/male_04" ),
    medic = mdl( "humans/group03m/male_01" ), soldier = mdl( "combine_soldier" ),
    elite = mdl( "combine_super_soldier" ), shotgunner = mdl( "combine_soldier" ), police = mdl( "police" ),
    zombie = mdl( "zombie/classic" ), poisonzombie = mdl( "zombie/poison" ), headcrab = mdl( "headcrabclassic" ),
    fastcrab = mdl( "headcrab" ), blackcrab = mdl( "headcrabblack" ), antlion = mdl( "antlion" ),
    vortigaunt = mdl( "vortigaunt" ), alyx = mdl( "alyx" ), barney = mdl( "barney" ),
  },
  weapon = {
    weapon_crowbar = mdl( "weapons/w_crowbar" ), weapon_stunstick = mdl( "weapons/w_stunbaton" ),
    weapon_physcannon = mdl( "weapons/w_physics" ), weapon_physgun = mdl( "weapons/w_physics" ),
    weapon_toolgun = mdl( "weapons/w_357" ), weapon_pistol = mdl( "weapons/w_pistol" ),
    weapon_357 = mdl( "weapons/w_357" ), weapon_smg1 = mdl( "weapons/w_smg1" ),
    weapon_ar2 = mdl( "weapons/w_irifle" ), weapon_shotgun = mdl( "weapons/w_shotgun" ),
    weapon_crossbow = mdl( "weapons/w_crossbow" ), weapon_rpg = mdl( "weapons/w_rocket_launcher" ),
    weapon_frag = mdl( "weapons/w_grenade" ), weapon_slam = mdl( "weapons/w_slam" ),
  },
}

-- the entries of the open tab, as { text, action, model }
local function entries()
  local tab, out = SBMenu.tab, {}
  local list = SBLists[ tab ]
  if ( tab == "sent" ) then list = SBScripted( "entity" ) end
  if ( tab == "weapon" ) then
    list = {}
    for _, v in ipairs( SBLists.weapon ) do list[ #list + 1 ] = v end
    for _, v in ipairs( SBScripted( "weapon" ) ) do list[ #list + 1 ] = v end
  end
  for _, v in ipairs( list or {} ) do
    local action
    if ( tab == "weapon" ) then action = function() Send( "give", v.id ) end
    elseif ( tab == "npc" ) then action = function() Send( "spawn", "npc", v.id, SBMenu.npcweapon ) end
    else action = function() Send( "spawn", tab, v.id ) end end
    local models = ICONMODELS[ tab ]
    local model = v.model
    if ( models ) then model = models[ v.id ] end
    out[ #out + 1 ] = { text = v.name, action = action, model = model }
  end
  return out
end

local function aiOff()
  local var = cvar.FindVar( "sb_ai_disabled" )
  return var ~= nil and var:GetInt() ~= 0
end

-- the weapons of the NPCs spawned next, as a list to pick from
local function weaponList()
  local out = {}
  for _, id in ipairs( SBLists.npcweapons ) do
    out[ #out + 1 ] = { text = SBLists.npcweaponnames[ id ], selected = SBMenu.npcweapon == id,
                        action = function() SBMenu.npcweapon = id; SBMenu.weaponlist = false; SBMenu.page = 1 end }
  end
  return out
end

-- a paged grid. Returns nothing; also used by the other tabs.
function CBuildMenu:Grid( list, columns, x, y, width )
  local per = columns * ROWS
  local pages = math.max( 1, math.ceil( #list / per ) )
  SBMenu.pages = pages
  SBMenu.page = math.min( math.max( SBMenu.page, 1 ), pages )
  local first = ( SBMenu.page - 1 ) * per
  for n = 1, per do
    local e = list[ first + n ]
    if ( e ) then
      local col, row = ( n - 1 ) % columns, math.floor( ( n - 1 ) / columns )
      self:Button( e.text, x + col * width / columns, y + row * 32, width / columns, 32, e.action, e.selected )
    end
  end
  if ( pages > 1 ) then
    self:Button( "< Prev", x, y + ROWS * 32 + 4, 80, 28, function() SBMenu.page = SBMenu.page - 1 end )
    self:Button( "Page " .. SBMenu.page .. "/" .. pages, x + 82, y + ROWS * 32 + 4, 90, 28, function() end )
    self:Button( "Next >", x + 174, y + ROWS * 32 + 4, 80, 28, function() SBMenu.page = SBMenu.page + 1 end )
  end
end

local ICONTABS = { prop = true, ragdoll = true, npc = true, weapon = true }
SBMenu.iconTabs = ICONTABS

-- a paged grid of pictures with names. The pictures are drawn in Paint, under
-- buttons that do not paint a background; until a picture is there, or if the
-- model gives none, the name alone shows.
local ICON_COLUMNS, ICON_ROWS, ICON = 6, 4, 64
function CBuildMenu:Icons( list, x, y, width )
  local per = ICON_COLUMNS * ICON_ROWS
  local pages = math.max( 1, math.ceil( #list / per ) )
  SBMenu.pages = pages
  SBMenu.page = math.min( math.max( SBMenu.page, 1 ), pages )
  local first = ( SBMenu.page - 1 ) * per
  local s = ScreenHeight() / 480
  local left = math.floor( ( ScreenWidth() - 640 * s ) / 2 )
  local cell = width / ICON_COLUMNS
  for n = 1, per do
    local e = list[ first + n ]
    if ( e ) then
      local cx = x + ( ( n - 1 ) % ICON_COLUMNS ) * cell
      local cy = y + math.floor( ( n - 1 ) / ICON_COLUMNS ) * ( ICON + 16 )
      if ( e.model ) then
        local picture = self:Button( "", cx, cy, cell, ICON, e.action )
        if ( picture ) then
          picture:SetPaintBackgroundEnabled( false )
          picture:SetPaintBorderEnabled( false )
        end
        self.icons[ #self.icons + 1 ] = { model = e.model, x = left + math.floor( ( cx + ( cell - ICON ) / 2 ) * s ),
                                          y = math.floor( cy * s ), size = math.floor( ICON * s ) - 2 }
        self:Button( e.text, cx, cy + ICON, cell, 16, e.action )
      else
        self:Button( e.text, cx, cy, cell, ICON + 16, e.action )
      end
    end
  end
  if ( pages > 1 ) then
    local py = y + ICON_ROWS * ( ICON + 16 ) + 4
    self:Button( "< Prev", x, py, 80, 28, function() SBMenu.page = SBMenu.page - 1 end )
    self:Button( "Page " .. SBMenu.page .. "/" .. pages, x + 82, py, 90, 28, function() end )
    self:Button( "Next >", x + 174, py, 80, 28, function() SBMenu.page = SBMenu.page + 1 end )
  end
end

local function cycle( list, value )
  for i, v in ipairs( list ) do
    if ( v == value ) then return list[ i % #list + 1 ] end
  end
  return list[ 1 ]
end
SBMenu.Cycle = cycle

-- the Tools tab: the tools on the left, the chosen one's settings beside them
local function format( v )
  return ( tostring( v ):gsub( "weapon_", "" ) )
end

local function value( tool, s )
  local t = SBMenu.settings[ tool ]
  local v = t and t[ s.key ]
  if ( v == nil ) then v = s.def end
  return v
end

local function set( tool, s, v )
  SBMenu.settings[ tool ] = SBMenu.settings[ tool ] or {}
  SBMenu.settings[ tool ][ s.key ] = v
  Send( "set", tool, s.key, tostring( v ) )
end

-- the server forgets its choices with the map: send them again
function SBMenu.SelectTool( id )
  SBMenu.tool = id
  Send( "tool", id )
  for key, v in pairs( SBMenu.settings[ id ] or {} ) do Send( "set", id, key, tostring( v ) ) end
end

local function toolsTab( menu )
  local n = #SBLists.tools
  -- two columns at most: the settings are to the right of them
  local rows = math.max( ROWS, math.ceil( n / 2 ) )
  local columns = n > rows and 2 or 1
  for i, t in ipairs( SBLists.tools ) do
    local col, row = math.floor( ( i - 1 ) / rows ), ( i - 1 ) % rows
    menu:Button( t.name, 8 + col * 104, 80 + row * 32, 104, 32, function() SBMenu.SelectTool( t.id ) end,
                 SBMenu.tool == t.id )
  end
  local tool = SBFind( SBLists.tools, SBMenu.tool )
  local x, y = 8 + columns * 104 + 8, 80
  local width = 502 - x
  for _, s in ipairs( tool.settings ) do
    local v = value( tool.id, s )
    local shown = v
    if ( s.kind == "bool" ) then shown = v == "1" and "yes" or "no" end
    local function step( by )
      if ( s.kind == "num" ) then
        set( tool.id, s, math.min( math.max( v + by * s.step, s.min ), s.max ) )
      elseif ( s.kind == "bool" ) then
        set( tool.id, s, v == "1" and "0" or "1" )
      else
        local i = 1
        for k, c in ipairs( s.values ) do
          if ( c == v ) then i = k end
        end
        set( tool.id, s, s.values[ ( i - 1 + by ) % #s.values + 1 ] )
      end
    end
    menu:Button( s.name .. ": " .. format( shown ), x, y, width - 80, 32, function() step( 1 ) end )
    menu:Button( "-", x + width - 80, y, 40, 32, function() step( -1 ) end )
    menu:Button( "+", x + width - 40, y, 40, 32, function() step( 1 ) end )
    y = y + 32
  end
  menu:Button( "Take the tool gun", x, y + 8, width, 32, function() Send( "give", "weapon_toolgun" ) end )
  -- what a key would do, for those without one bound
  for i, p in ipairs( tool.power or {} ) do
    menu:Button( p[ 2 ], x, y + 8 + i * 32, width, 32, function() Send( "power", p[ 1 ] ) end )
  end
end
TABS[ #TABS ].draw = toolsTab

-- five places per map; hl2sb_save and hl2sb_load take any name
TABS[ #TABS - 1 ].draw = function( menu )
  for i = 1, 5 do
    local name = "slot" .. i
    menu:Button( "Save " .. i, 80, 80 + ( i - 1 ) * 36, 160, 36, function() Send( "save", name ) end )
    menu:Button( "Load " .. i, 248, 80 + ( i - 1 ) * 36, 160, 36, function() Send( "load", name ) end )
  end
end

function CBuildMenu:Update()
  self.used = 0
  self.actions = {}
  self.icons = {}
  local width = 640 / #TABS
  for i, t in ipairs( TABS ) do
    self:Button( t.name, ( i - 1 ) * width, 36, width, 32, function() SBMenu.tab = t.id; SBMenu.page = 1; SBMenu.weaponlist = false end,
                 SBMenu.tab == t.id )
  end
  self:Button( "Undo", 510, 80, 122, 32, function() Send( "undo" ) end )
  self:Button( "Remove all mine", 510, 116, 122, 32, function() Send( "removeall" ) end )
  self:Button( "Clean up all", 510, 152, 122, 32, function() Send( "cleanup" ) end )
  self:Button( "Remove everything", 510, 188, 122, 32, function() Send( "removeeverything" ) end )

  if ( SBMenu.tab ~= "prop" ) then sbox.HideSearchBox() end

  local special
  for _, t in ipairs( TABS ) do
    if ( t.id == SBMenu.tab ) then special = t.draw end
  end
  if ( special ) then
    special( self )
  else
    if ( SBMenu.tab == "npc" and SBMenu.weaponlist ) then
      self:Grid( weaponList(), 2, 8, 80, 494 )
    elseif ( ICONTABS[ SBMenu.tab ] ) then
      self:Icons( entries(), 8, 80, 496 )
    else
      self:Grid( entries(), COLUMNS, 8, 80, 494 )
    end
    if ( SBMenu.tab == "npc" ) then
      local open = SBMenu.weaponlist
      self:Button( open and "Back to the NPCs" or "Weapon: " .. SBLists.npcweaponnames[ SBMenu.npcweapon ] .. " ...",
                   270, 404, 232, 28, function() SBMenu.weaponlist = not open; SBMenu.page = 1 end )
      -- shows how it is, which the host may have changed
      self.aiShown = aiOff()
      self:Button( self.aiShown and "NPC AI: OFF" or "NPC AI: on", 510, 232, 122, 32,
                   function() Send( "ai", aiOff() and "0" or "1" ) end )
    end
  end

  for i = self.used + 1, #self.buttons do
    self.buttons[ i ]:SetVisible( false )
  end
end

function CBuildMenu:OnMouseWheeled( delta )
  if ( SBMenu.tab == "prop" and SBProps.OverTree() ) then
    SBMenu.treescroll = SBMenu.treescroll - delta * 3
  else
    SBMenu.page = SBMenu.page - delta
  end
  self:Update()
end

function CBuildMenu:Paint()
  SBProps.Poll( self )
  if ( SBMenu.tab == "npc" and self.aiShown ~= aiOff() ) then self:Update() end
  for _, i in ipairs( self.icons or {} ) do
    sbox.DrawModelIcon( i.model, i.x, i.y, i.size )
  end
  local font = self.m_hFonts.title
  if ( not font ) then return end
  local s = ScreenHeight() / 480
  surface.DrawSetTextFont( font )
  surface.DrawSetTextColor( 255, 255, 255, 255 )
  surface.DrawSetTextPos( math.floor( ( ScreenWidth() - 640 * s ) / 2 + 10 * s ), math.floor( 10 * s ) )
  surface.DrawPrintText( "Spawn menu" )
end

-------------------------------------------------------------------------------
-- Purpose: shows/hides the build menu
-------------------------------------------------------------------------------
function CBuildMenu:ShowPanel(bShow)
	-- letting go of the menu key leaves it open while the search box is typed in
	if ( not bShow and select( 2, sbox.SearchText() ) ) then
		return;
	end

	if ( self:IsVisible() == bShow ) then
		return;
	end

	if ( bShow ) then
		self:Update();

		self:SetMouseInputEnabled( true );
		self:SetVisible( true )
		self:MakePopup();
		-- the search box has to be above the menu again
		self:Update();
		-- the keys stay with the game, so that letting go of the menu key is seen
		self:SetKeyBoardInputEnabled( false );

		if ( self.m_lastx and self.m_lasty ) then
			input.SetCursorPos( self.m_lastx, self.m_lasty )
		end
	else
		self.m_lastx, self.m_lasty = input.GetCursorPos()

		self:SetVisible( false );
		self:SetMouseInputEnabled( false );
	end
end

function CBuildMenu:OnClose()
	self.BaseClass.OnClose( self );
end

vgui.register( CBuildMenu, "CBuildMenu", "Panel" )
