include("testlib_load.lua")
local T = LUATEST

T.ok("anim_list", "the list of animations opened and takes the mouse", function()
  local p = SBAnim.panel
  local b = p and p.buttons[1]
  return p:IsVisible() and p:IsMouseInputEnabled() and b and b:IsMouseInputEnabled() and #SBAnim.list > 50,
         tostring(p:IsVisible()) .. " " .. #(SBAnim.list or {})
end)
T.ok("anim_filter", "the gesture filter narrows the list", function()
  local all, gestures = SBAnim.Visible(SBAnim.list, 1), SBAnim.Visible(SBAnim.list, 2)
  return #gestures > 0 and #gestures < #all, #gestures .. " of " .. #all
end)
SBAnim.Close()
T.raises("icon_path_checked", "not a model path", function() sbox.IconState("models/../cfg/x.mdl") end)
T.ok("icon_asked", "a picture is asked for", function()
  local state = sbox.IconState("models/props_c17/oildrum001.mdl")
  sbox.IconState("models/no/such_model.mdl")
  return state == "waiting" or state == "ready", state
end)
T.done("features_client")
