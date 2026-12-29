-- The Props tab of the spawn menu (client): a tree of spawn lists on the left
-- (spawnlists_gmod.lua, laid out as Garry's Mod's), their models as pictures on
-- the right, and "All models": every installed model by folder, with a search.
-- Only what is installed is shown.

require( "hook" )
require( "surface" )

local ScreenWidth = UTIL.ScreenWidth
local ScreenHeight = UTIL.ScreenHeight

SBMenu.node = SBMenu.node or "basics"
SBMenu.open = SBMenu.open or {}
SBMenu.treescroll = SBMenu.treescroll or 0
SBMenu.folder = SBMenu.folder or "models/"
SBMenu.search = SBMenu.search or ""

local Props = {}
SBProps = Props

-- layout, in the 640x480 of CBuildMenu:Button
local TREE_X, TREE_W, TREE_TOP, TREE_ROW, TREE_ROWS = 4, 152, 80, 18, 18
local X, W, TOP, BOTTOM = 160, 346, 80, 404
local CELLS, ICON, CELL_H = 5, 64, 80
local FOLDERS, ROW_H = 3, 20

-- every installed model: sorted, and as a set
function Props.Installed()
  if ( not Props.list ) then
    Props.list = sbox.Models()
    Props.set = {}
    for _, path in ipairs( Props.list ) do Props.set[ path ] = true end
  end
  return Props.list, Props.set
end

local function basename( path )
  return path:match( "([^/]+)%.mdl$" ) or path
end

local function modelitem( path, skin, body )
  return { model = path, skin = skin, body = body, text = basename( path ) }
end

-- the items of a list's text: what is installed, a header only before something
local function parse( text, set )
  local out, header, count = {}, nil, 0
  for line in text:gmatch( "[^\n]+" ) do
    if ( line:sub( 1, 1 ) == "#" ) then
      header = line:sub( 2 )
    else
      local name, skin, body = line:match( "^([^;]+);?([^;]*);?([^;]*)$" )
      local path = "models/" .. name .. ".mdl"
      if ( set[ path ] ) then
        if ( header ) then
          out[ #out + 1 ] = { header = header }
          header = nil
        end
        out[ #out + 1 ] = modelitem( path, skin ~= "" and skin or nil, body ~= "" and body or nil )
        count = count + 1
      end
    end
  end
  return out, count
end

-- the tree: roots, each { key, name, items, count, children }
function Props.Tree()
  if ( Props.tree ) then return Props.tree end
  local _, set = Props.Installed()
  local basics = {}
  for _, v in ipairs( SBLists.prop ) do
    basics[ #basics + 1 ] = { model = v.model, id = v.id, text = v.name }
  end
  local roots = { { key = "basics", name = "Basics", items = basics, count = #basics, children = {} } }
  local byid = {}
  for _, c in ipairs( SBGModLists ) do
    local items, count = parse( c.items, set )
    byid[ c.id ] = { key = "g" .. c.id, name = c.name, items = items, count = count, children = {}, parent = c.parent }
  end
  for _, c in ipairs( SBGModLists ) do
    local node = byid[ c.id ]
    local list = node.parent == 0 and roots or byid[ node.parent ].children
    list[ #list + 1 ] = node
  end
  -- an empty one goes, a parent stays while a child has something
  local function prune( list )
    for i = #list, 1, -1 do
      local node = list[ i ]
      prune( node.children )
      if ( node.count == 0 and #node.children == 0 ) then table.remove( list, i ) end
    end
  end
  prune( roots )
  roots[ #roots + 1 ] = { key = "all", name = "All models", items = {}, count = #Props.list, children = {} }
  Props.tree = roots
  return roots
end

function Props.Node( key, list )
  for _, node in ipairs( list or Props.Tree() ) do
    if ( node.key == key ) then return node end
    local found = Props.Node( key, node.children )
    if ( found ) then return found end
  end
end

-- what "All models" shows: the folders and models of one folder, or everything
-- whose path has all the words searched for
function Props.Folder( folder, search )
  local list = Props.Installed()
  local key = folder .. "\n" .. search
  if ( Props.folderkey == key ) then return Props.folderitems end
  local out = {}
  local words = {}
  for word in search:lower():gmatch( "%S+" ) do words[ #words + 1 ] = word end
  if ( #words > 0 ) then
    for _, path in ipairs( list ) do
      local rest, found = path:sub( 8, -5 ), true
      for _, word in ipairs( words ) do
        if ( not rest:find( word, 1, true ) ) then
          found = false
          break
        end
      end
      if ( found ) then out[ #out + 1 ] = modelitem( path ) end
    end
  else
    local seen, files = {}, {}
    for _, path in ipairs( list ) do
      if ( path:sub( 1, #folder ) == folder ) then
        local rest = path:sub( #folder + 1 )
        local sub = rest:match( "^([^/]+)/" )
        if ( not sub ) then
          files[ #files + 1 ] = modelitem( path )
        elseif ( not seen[ sub ] ) then
          seen[ sub ] = true
          out[ #out + 1 ] = { folder = folder .. sub .. "/", text = sub .. "/" }
        end
      end
    end
    for _, v in ipairs( files ) do out[ #out + 1 ] = v end
  end
  Props.folderkey, Props.folderitems = key, out
  return out
end

-- cuts items into pages: each a list of { item, x, y, w, h }
function Props.Layout( items, top )
  local pages, page = { {} }, nil
  page = pages[ 1 ]
  local y, col, kind = top, 0, nil
  local function fit( h )
    if ( y + h > BOTTOM and #page > 0 ) then
      page = {}
      pages[ #pages + 1 ] = page
      y = top
    end
  end
  local heights = { model = CELL_H, folder = ROW_H }
  local columns = { model = CELLS, folder = FOLDERS }
  local function endrow()
    if ( col > 0 ) then
      y = y + heights[ kind ]
      col = 0
    end
  end
  for n, item in ipairs( items ) do
    if ( item.header ) then
      endrow()
      -- not at the foot of a page, without what it heads
      fit( 16 + CELL_H )
      page[ #page + 1 ] = { item = item, x = X, y = y, w = W, h = 16 }
      y = y + 16
    else
      local k = item.folder and "folder" or "model"
      if ( k ~= kind ) then endrow() end
      kind = k
      if ( col == 0 ) then fit( heights[ k ] ) end
      local w = W / columns[ k ]
      page[ #page + 1 ] = { item = item, x = X + col * w, y = y, w = w, h = heights[ k ] }
      col = col + 1
      if ( col == columns[ k ] ) then endrow() end
    end
  end
  return pages
end

-- asks the server for the model (or the entry of the Basics list)
function Props.Spawn( item )
  if ( item.id ) then
    SBMenu.Send( "spawn", "prop", item.id )
  else
    SBMenu.Send( "spawn", "model", SBModelId( item.model, item.skin, item.body ) )
  end
end

function Props.Choose( node )
  if ( #node.children > 0 ) then
    -- a second click on the chosen one closes it
    SBMenu.open[ node.key ] = not SBMenu.open[ node.key ] or SBMenu.node ~= node.key
  end
  SBMenu.node = node.key
  SBMenu.page = 1
end

function Props.SetSearch( text )
  SBMenu.search = text
  SBMenu.page = 1
end

local function label( menu, text, x, y, w, h )
  local b = menu:Button( text, x, y, w, h, function() end )
  if ( b ) then
    b:SetPaintBackgroundEnabled( false )
    b:SetPaintBorderEnabled( false )
  end
end

local function drawTree( menu )
  local rows = {}
  local function add( list, depth )
    for _, node in ipairs( list ) do
      rows[ #rows + 1 ] = { node = node, depth = depth }
      if ( SBMenu.open[ node.key ] ) then add( node.children, depth + 1 ) end
    end
  end
  add( Props.Tree(), 0 )
  Props.rows = rows
  SBMenu.treescroll = math.max( 0, math.min( SBMenu.treescroll, #rows - TREE_ROWS ) )
  for i = 1, TREE_ROWS do
    local row = rows[ SBMenu.treescroll + i ]
    if ( not row ) then break end
    local node = row.node
    local mark = #node.children == 0 and "" or ( SBMenu.open[ node.key ] and "- " or "+ " )
    local indent = row.depth * 12
    menu:Button( mark .. node.name, TREE_X + indent, TREE_TOP + ( i - 1 ) * TREE_ROW, TREE_W - indent, TREE_ROW,
                 function() Props.Choose( node ) end, SBMenu.node == node.key )
  end
  if ( #rows > TREE_ROWS ) then
    local y = TREE_TOP + TREE_ROWS * TREE_ROW + 4
    menu:Button( "Up", TREE_X, y, TREE_W / 2, 24, function() SBMenu.treescroll = SBMenu.treescroll - 6 end )
    menu:Button( "Down", TREE_X + TREE_W / 2, y, TREE_W / 2, 24,
                 function() SBMenu.treescroll = SBMenu.treescroll + 6 end )
  end
end

-- a rectangle of the 640x480 layout in pixels
local function pixels( x, y, w, h )
  local s = ScreenHeight() / 480
  local left = math.floor( ( ScreenWidth() - 640 * s ) / 2 )
  return left + math.floor( x * s ), math.floor( y * s ), math.floor( w * s ), math.floor( h * s )
end

local function draw( menu )
  local start = sbox.Clock()
  drawTree( menu )
  local node = Props.Node( SBMenu.node ) or Props.Node( "basics" )
  local items, top = node.items, TOP
  if ( node.key == "all" ) then
    local x, y, w, h = pixels( X, TOP, W - 84, 16 )
    sbox.SearchBox( menu, x, y, w, h )
    local text, typing = sbox.SearchText()
    if ( not typing and text ~= SBMenu.search ) then sbox.SetSearchText( SBMenu.search ) end
    menu:Button( "Clear search", X + W - 82, TOP, 82, 16, function()
      Props.SetSearch( "" )
      sbox.SetSearchText( "" )
    end )
    items = Props.Folder( SBMenu.folder, SBMenu.search )
    if ( SBMenu.search == "" ) then
      if ( SBMenu.folder ~= "models/" ) then
        menu:Button( "Folder up", X, TOP + 19, 80, 18, function()
          SBMenu.folder = SBMenu.folder:match( "^(.*/)[^/]+/$" ) or "models/"
          SBMenu.page = 1
        end )
      end
      label( menu, SBMenu.folder, X + 84, TOP + 19, W - 84, 18 )
    else
      label( menu, #items .. " models found", X, TOP + 19, W, 18 )
    end
    top = TOP + 40
  else
    sbox.HideSearchBox()
  end

  local pages = Props.Layout( items, top )
  SBMenu.pages = #pages
  SBMenu.page = math.min( math.max( SBMenu.page, 1 ), #pages )
  local s = ScreenHeight() / 480
  for _, cell in ipairs( pages[ SBMenu.page ] ) do
    local item = cell.item
    if ( item.header ) then
      label( menu, "- " .. item.header .. " -", cell.x, cell.y, cell.w, cell.h )
    elseif ( item.folder ) then
      menu:Button( item.text, cell.x, cell.y, cell.w, cell.h, function()
        SBMenu.folder = item.folder
        SBMenu.page = 1
      end )
    else
      local action = function() Props.Spawn( item ) end
      local picture = menu:Button( "", cell.x, cell.y, cell.w, ICON, action )
      if ( picture ) then
        picture:SetPaintBackgroundEnabled( false )
        picture:SetPaintBorderEnabled( false )
      end
      local x, y = pixels( cell.x + ( cell.w - ICON ) / 2, cell.y, ICON, ICON )
      menu.icons[ #menu.icons + 1 ] = { model = item.model, x = x, y = y, size = math.floor( ICON * s ) - 2 }
      menu:Button( item.text, cell.x, cell.y + ICON, cell.w, CELL_H - ICON, action )
    end
  end
  if ( #pages > 1 ) then
    local y = BOTTOM + 4
    menu:Button( "< Prev", X, y, 80, 28, function() SBMenu.page = SBMenu.page - 1 end )
    menu:Button( "Page " .. SBMenu.page .. "/" .. #pages, X + 82, y, 100, 28, function() end )
    menu:Button( "Next >", X + 184, y, 80, 28, function() SBMenu.page = SBMenu.page + 1 end )
  end
  Props.drawtime = sbox.Clock() - start
end

-- true if the cursor is over the tree: the wheel scrolls it then
function Props.OverTree()
  local x = input.GetCursorPos()
  local right = pixels( X, 0, 0, 0 )
  return x < right
end

-- the box is typed in while the menu is painted: its text is looked at then
function Props.Poll( menu )
  if ( SBMenu.tab ~= "prop" or SBMenu.node ~= "all" ) then return end
  local text = sbox.SearchText()
  if ( text ~= SBMenu.search ) then
    Props.SetSearch( text )
    menu:Update()
  end
end

SBMenu.tabs[ 1 ].draw = draw

-- a green halo at the origin of every effect while the physics gun is out: they
-- have nothing else to take hold of
local halo

function SBHalos()
  local ply = _R.CBasePlayer.GetLocalPlayer()
  if ( not IsValid( ply ) or not ply:IsAlive() ) then return {} end
  local weapon = ply:GetActiveWeapon()
  if ( not IsValid( weapon ) or weapon:GetClassname() ~= "weapon_physgun" ) then return {} end
  return sbox.EffectHalos()
end

hook.add( "HudViewportPaint", "sb_effecthalos", function()
  local halos = SBHalos()
  if ( #halos == 0 ) then return end
  if ( not halo ) then
    halo = surface.CreateNewTextureID()
    surface.DrawSetTextureFile( halo, "sprites/light_glow02_add_noz", 1, false )
  end
  surface.DrawSetTexture( halo )
  surface.DrawSetColor( 60, 255, 60, 255 )
  for _, h in ipairs( halos ) do
    local size = math.floor( math.max( 14, math.min( 80, 8000 / math.max( h.distance, 1 ) ) ) * ScreenHeight() / 480 )
    -- twice: the glow adds up to something that shows against a bright wall
    surface.DrawTexturedRect( h.x - size, h.y - size, h.x + size, h.y + size )
    surface.DrawTexturedRect( h.x - size / 2, h.y - size / 2, h.x + size / 2, h.y + size / 2 )
  end
end )
