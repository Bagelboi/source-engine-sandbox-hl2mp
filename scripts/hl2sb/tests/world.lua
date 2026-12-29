-- texts in the world and the server's sound function (server)
include("testlib_load.lua")
local T = LUATEST

T.ok("text3d_create", "a text is made, changed and follows an entity", function()
  local ent = text3d.Create({ pos = Vector(0, 0, 100), text = "two\nlines", color = Color(255, 0, 0, 255),
                              size = 10, font = "title", facing = "upright" })
  local other = CreateEntityByName("info_target")
  other:DispatchSpawn()
  ent:Follow(other, Vector(0, 0, 50))
  ent:SetFacing("fixed", QAngle(0, 90, 0), true)
  local got = ent:GetClassname() .. " " .. ent:GetText()
  UTIL.Remove(ent)
  UTIL.Remove(other)
  return got == "sb_text3d two\nlines", got
end)
T.ok("text3d_limit", "the number of texts is limited and long text is cut", function()
  local made = {}
  for i = 1, 70 do
    local ent = sbtext.Create()
    if not ent then break end
    made[#made + 1] = ent
  end
  sbtext.SetText(made[1], string.rep("x", 2000))
  local length = #sbtext.GetText(made[1])
  local full = sbtext.Create() == nil
  for _, ent in ipairs(made) do UTIL.Remove(ent) end
  -- texts of the tests before may still be there
  return full and #made >= 60 and #made <= 64 and length == 511, #made .. " " .. length
end)
T.raises("text3d_bad_size", "out of range", function()
  sbtext.SetSize(sbtext.Create(), 0 / 0)
end)
T.raises("sound_bad_url", "url", function() sbaudio.Play({ url = "file:///c:/a.wav" }) end)
T.done("world")
