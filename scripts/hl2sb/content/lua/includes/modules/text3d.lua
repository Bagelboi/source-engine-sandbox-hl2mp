-- text3d.Create{ ... }: a text in the world that every player sees (server).
-- On top of sbtext (C++, game/server/hl2sb/sb_text3d.cpp).

local sbtext = sbtext
if not sbtext then return end

text3d = text3d or {}

local methods = {
  "SetText", "GetText", "SetColor", "SetSize", "SetFont", "SetFacing", "SetDoubleSided", "SetMaxDistance",
}

-- pos, text, color, size (height of a line in units), font ("default", "bold",
-- "mono", "title"), facing ("billboard", "upright", "fixed"), angle, relative,
-- doublesided, distance, parent, offset, owner (a player: undo removes it)
function text3d.Create( t )
  local ent = sbtext.Create()
  if not ent then return nil end
  for _, name in ipairs( methods ) do ent[ name ] = sbtext[ name ] end
  -- not SetParent: entities have their own
  ent.Follow = sbtext.SetParent
  local ok, err = pcall( function()
    if t.pos then ent:SetAbsOrigin( t.pos ) end
    if t.text then ent:SetText( t.text ) end
    if t.color then ent:SetColor( t.color ) end
    if t.size then ent:SetSize( t.size ) end
    if t.font then ent:SetFont( t.font ) end
    ent:SetFacing( t.facing or ( t.angle and "fixed" or "billboard" ), t.angle, t.relative )
    if t.doublesided ~= nil then ent:SetDoubleSided( t.doublesided ) end
    if t.distance then ent:SetMaxDistance( t.distance ) end
    if t.parent then ent:Follow( t.parent, t.offset or Vector( 0, 0, 80 ) ) end
  end )
  if not ok then
    UTIL.Remove( ent )
    error( err, 2 )
  end
  -- the sandbox's undo and clean up
  if t.owner and SB and SB.Add then
    SB.Add( { t = "obj", cat = "text3d", ent = ent, owner = SB.Owner( t.owner ) } )
  end
  return ent
end
