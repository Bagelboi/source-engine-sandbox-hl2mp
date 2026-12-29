-- the Props tab: the tree, what is installed, "All models" and its search (client)
include("testlib_load.lua")
local T = LUATEST
local menu = gBuildMenuInterface

T.ok("tree", "Basics first, All models last, only categories with models", function()
  local tree = SBProps.Tree()
  local n, empty = 0, {}
  local function walk(list)
    for _, node in ipairs(list) do
      n = n + 1
      if node.key ~= "all" and node.count == 0 and #node.children == 0 then empty[#empty + 1] = node.name end
      walk(node.children)
    end
  end
  walk(tree)
  local hl2
  for _, node in ipairs(tree) do
    if node.name == "Half-Life 2" then hl2 = node end
  end
  return tree[1].key == "basics" and tree[#tree].key == "all" and hl2 and #hl2.children > 5 and #empty == 0, n
end)
T.ok("tree_installed", "every listed item is installed and a header has something below", function()
  local _, set = SBProps.Installed()
  local bad
  local function walk(list)
    for _, node in ipairs(list) do
      for i, item in ipairs(node.items) do
        if item.model and not set[item.model] then bad = item.model end
        if item.header and not (node.items[i + 1] or {}).model then bad = "header " .. item.header end
      end
      walk(node.children)
    end
  end
  walk(SBProps.Tree())
  return bad == nil, bad
end)
T.ok("pages", "no page runs over the bottom, and none loses an item", function()
  local items = { { header = "a" } }
  for i = 1, 47 do items[#items + 1] = { model = "x" } end
  items[#items + 1] = { header = "b" }
  items[#items + 1] = { folder = "y" }
  local seen, low = 0, 0
  for _, page in ipairs(SBProps.Layout(items, 80)) do
    for _, cell in ipairs(page) do
      seen = seen + 1
      low = math.max(low, cell.y + cell.h)
    end
  end
  return seen == #items and low <= 404, seen .. " " .. low
end)
T.ok("folders", "All models goes through folders", function()
  local top = SBProps.Folder("models/", "")
  local junk = SBProps.Folder("models/props_junk/", "")
  local sub
  for _, v in ipairs(top) do
    if v.folder == "models/props_junk/" then sub = true end
  end
  return sub and #junk > 20 and junk[#junk].model:find("^models/props_junk/") ~= nil, #top .. " " .. #junk
end)
T.ok("search", "a search finds models by all its words", function()
  local found = SBProps.Folder("models/", "Crate WOOD")
  for _, v in ipairs(found) do
    if not (v.model:find("crate") and v.model:find("wood")) then return false, v.model end
  end
  return #found > 2 and #SBProps.Folder("models/", "nothingiscalledthis") == 0, #found
end)
T.ok("menu_all", "the menu shows All models with the search box", function()
  SBMenu.tab, SBMenu.node, SBMenu.page = "prop", "all", 1
  SBProps.SetSearch("oildrum")
  menu:ShowPanel(true)
  menu:Update()
  sbox.SetSearchText("oildrum")
  local text = sbox.SearchText()
  local icons = #menu.icons
  SBProps.SetSearch("")
  SBMenu.node = "basics"
  menu:Update()
  menu:ShowPanel(false)
  return text == "oildrum" and icons > 0 and icons <= 20 and menu.used < #menu.buttons + 1, text .. " " .. icons
end)
T.ok("menu_time", "the menu opens quickly", function()
  SBProps.tree, SBProps.list = nil, nil
  local start = sbox.Clock()
  SBMenu.tab = "prop"
  menu:ShowPanel(true)
  local first = sbox.Clock() - start
  menu:ShowPanel(false)
  start = sbox.Clock()
  menu:ShowPanel(true)
  local second = sbox.Clock() - start
  menu:ShowPanel(false)
  print(string.format("proplists: menu opened in %.3f s the first time, %.3f s after", first, second))
  return first < 3 and second < 0.2, string.format("%.3f %.3f", first, second)
end)
T.done("proplists_client")
