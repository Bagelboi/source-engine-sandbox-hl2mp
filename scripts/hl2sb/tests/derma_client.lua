-- the Derma library and the text fields (client)
include("testlib_load.lua")
local T = LUATEST

LUATEST_DERMA = {}
local D = LUATEST_DERMA

T.ok("library", "vgui.Create and the controls are there", function()
  for _, name in ipairs({ "DPanel", "DFrame", "DLabel", "DButton", "DTextEntry", "DScrollPanel", "DCheckBox",
      "DCheckBoxLabel", "DComboBox", "DMenu", "DListView", "DPropertySheet", "DNumSlider", "DImage",
      "DProgress", "DCollapsibleCategory", "DTree", "DMenuBar", "RichText" }) do
    if not vgui.GetControlTable(name) then return false, name end
  end
  return type(vgui.Create) == "function" and type(Derma_Message) == "function", "all"
end)
T.ok("create_all", "every control can be made and removed", function()
  local frame = vgui.Create("DFrame")
  for _, name in ipairs({ "DPanel", "DLabel", "DButton", "DTextEntry", "DScrollPanel", "DCheckBox",
      "DCheckBoxLabel", "DComboBox", "DListView", "DPropertySheet", "DNumSlider", "DImage",
      "DProgress", "DCollapsibleCategory", "DTree", "DMenuBar", "RichText", "DCategoryList" }) do
    local p = vgui.Create(name, frame)
    p:InvalidateLayout(true)
  end
  frame:InvalidateLayout(true)
  local n = #frame:GetChildren()
  frame:Remove()
  return n >= 18 and not IsValid(frame), n
end)
T.ok("register", "vgui.Register inherits and Init runs from the base", function()
  local order = {}
  vgui.Register("LuaTestBase", { Init = function() order[#order + 1] = "base" end, Hello = function() return 1 end }, "DPanel")
  vgui.Register("LuaTestChild", { Init = function() order[#order + 1] = "child" end }, "LuaTestBase")
  local p = vgui.Create("LuaTestChild")
  local got = table.concat(order, " ") .. " " .. p:Hello()
  p:Remove()
  return got == "base child 1", got
end)
T.ok("docking", "TOP, LEFT and FILL take their places inside the padding", function()
  local p = vgui.Create("DPanel")
  p:SetSize(200, 100)
  p:DockPadding(2, 3, 4, 5)
  local top = vgui.Create("DPanel", p)
  top:SetTall(10) top:Dock(TOP) top:DockMargin(1, 1, 1, 1)
  local left = vgui.Create("DPanel", p)
  left:SetWide(30) left:Dock(LEFT)
  local fill = vgui.Create("DPanel", p)
  fill:Dock(FILL)
  p:InvalidateLayout(true)
  local x, y = fill:GetPos()
  local w, h = fill:GetSize()
  local tx, ty = top:GetPos()
  local got = table.concat({ tx, ty, top:GetWide(), x, y, w, h }, " ")
  p:Remove()
  return got == "3 4 192 32 15 164 80", got
end)
T.ok("text_field", "text, lines, caret, selection and insert", function()
  local e = vgui.Create("DTextEntry")
  e:SetSize(200, 100)
  e:SetMultiline(true)
  local changes = 0
  e.OnChange = function() changes = changes + 1 end
  e:SetText("one\ntwo")
  e:SetCaretPos(5)
  local line, column = e:GetCaretLineColumn()
  e:SetSelection(0, 3)
  local selected = e:GetSelectedText()
  e:InsertText("1")
  e:SetCaretPos(1000)
  e:InsertText("\nthree \195\169")
  local got = table.concat({ line, column, selected, (e:GetText():gsub("\n", "/")), e:GetCaretPos(), changes }, "|")
  e:Remove()
  return got == "2|2|one|1/two/three \195\169|13|2", got
end)
T.ok("text_limits", "a single line drops newlines and the length is limited", function()
  local e = vgui.Create("DTextEntry")
  e:InsertText("a\nb")
  local first = e:GetText()
  e:SetMaximumCharCount(3)
  e:InsertText("cdef")
  local second = e:GetText()
  e:SetText("123456")
  local got = first .. "|" .. second .. "|" .. e:GetText()
  e:Remove()
  return got == "ab|abc|123", got
end)
T.raises("text_not_ours", "TextEntry expected", function()
  _R.TextEntry.GetText(VGui_GetClientLuaRootPanel())
end)
T.ok("check_combo_list", "values and callbacks of the common controls", function()
  local box = vgui.Create("DCheckBoxLabel")
  local seen = {}
  box.OnChange = function(_, v) seen[#seen + 1] = tostring(v) end
  box:SetValue(true)
  local combo = vgui.Create("DComboBox")
  combo:AddChoice("a", 1) combo:AddChoice("b", 2, true)
  local _, data = combo:GetSelected()
  local list = vgui.Create("DListView")
  list:AddColumn("name")
  list:AddLine("b") list:AddLine("a")
  list:SortByColumn(1)
  list:SelectItem(list:GetLine(2))
  local slider = vgui.Create("DNumSlider")
  slider:SetMinMax(0, 10) slider:SetDecimals(0) slider:SetValue(12.4)
  local got = table.concat({ seen[1], data, list:GetSelected()[1]:GetColumnText(1), list.Sorted[1]:GetColumnText(1), slider:GetValue() }, " ")
  box:Remove() combo:Remove() list:Remove() slider:Remove()
  return got == "true 2 a a 10", got
end)
D.gone = vgui.Create("DFrame")
D.gone:Remove()
T.done("derma_client")
