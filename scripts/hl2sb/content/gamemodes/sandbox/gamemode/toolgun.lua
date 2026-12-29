-- The tool gun (server): which tool a player holds, its settings, what has been
-- picked, and calling the tool when the weapon fires. Each tool is a file in
-- toolgun/.
-- The layout (left, right, reload, picked objects and a stage) follows gmod's
-- tool gun: gamemodes/sandbox/entities/weapons/gmod_tool/{shared,object}.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB = SB or {}
SB.Tools = {}
SB.Players = {}

function SB.State( ply )
  local i = ply:entindex()
  local st = SB.Players[ i ]
  -- the index is taken over by the next player
  if ( not st or st.ply ~= ply ) then
    st = { ply = ply, tool = "weld", settings = {}, picks = {} }
    SB.Players[ i ] = st
  end
  return st
end

local function setting( tool, key )
  local t = SBFind( SBLists.tools, tool )
  if ( not t ) then return nil end
  for _, s in ipairs( t.settings ) do
    if ( s.key == key ) then return s end
  end
end

-- value if it is allowed for the setting, else nil
function SB.CheckSetting( s, value )
  if ( s.kind == "num" ) then
    local n = tonumber( value )
    if ( not n or n ~= n ) then return nil end
    return math.min( math.max( n, s.min ), s.max )
  end
  if ( s.kind == "bool" ) then
    if ( value == "0" or value == "1" ) then return value end
    return nil
  end
  for _, v in ipairs( s.values ) do
    if ( v == value ) then return v end
  end
end

-- the current tool's settings, defaults filled in
function SB.Config( ply, tool )
  local st = SB.State( ply )
  local cfg = {}
  for _, s in ipairs( SBFind( SBLists.tools, tool ).settings ) do
    local v = st.settings[ tool ] and st.settings[ tool ][ s.key ]
    if ( v == nil ) then v = s.def end
    cfg[ s.key ] = v
  end
  return cfg
end

local function stage( ply, st )
  local weapon = ply:HasNamedPlayerItem( "weapon_toolgun" )
  if ( IsValid( weapon ) ) then weapon.m_iClip2 = #st.picks end
end

function SB.ClearPicks( ply )
  local st = SB.State( ply )
  st.picks = {}
  stage( ply, st )
end

SB.AddAction( "tool", function( ply, args )
  if ( not SBFind( SBLists.tools, args[ 1 ] or "" ) ) then return false, "unknown tool" end
  SB.State( ply ).tool = args[ 1 ]
  SB.ClearPicks( ply )
  return true
end )

SB.AddAction( "set", function( ply, args )
  local s = setting( args[ 1 ], args[ 2 ] )
  if ( not s ) then return false, "unknown setting" end
  local value = SB.CheckSetting( s, args[ 3 ] )
  if ( value == nil ) then return false, "bad value" end
  local st = SB.State( ply )
  st.settings[ args[ 1 ] ] = st.settings[ args[ 1 ] ] or {}
  st.settings[ args[ 1 ] ][ args[ 2 ] ] = value
  return true
end )

-- what a trace hit, to join things with: { ent (nil: world), pos, normal }.
-- nil if it is nothing a tool can use.
function SB.Target( tr )
  local ent = tr.m_pEnt
  if ( not IsValid( ent ) ) then return nil end
  if ( ent:entindex() == 0 ) then ent = nil
  elseif ( not SB.Joinable( ent ) ) then return nil end
  return { ent = ent, pos = tr.endpos, normal = tr.normal }
end

-- remembers a target, kept relative to it since it may move before the next click
function SB.Pick( ply, target )
  local st = SB.State( ply )
  local ent = target.ent
  st.picks[ #st.picks + 1 ] = { ent = ent, lp = SB.ToLocal( ent, target.pos ),
                                ln = SB.ToLocal( ent, target.pos + target.normal * 16 ) }
  return true
end

-- the picked thing where it is now, or nil if it is gone
function SB.Picked( ply, i )
  local p = SB.State( ply ).picks[ i ]
  if ( not p ) then return nil end
  if ( p.ent and not IsValid( p.ent ) ) then return nil end
  local pos = SB.ToWorld( p.ent, p.lp )
  local normal = ( SB.ToWorld( p.ent, p.ln ) - pos ) / 16
  return { ent = p.ent, pos = pos, normal = normal }
end

-- the usual two clicks: fn( first, second ) joins them
function SB.TwoPicks( ply, tr, fn )
  local target = SB.Target( tr )
  if ( not target ) then return false, "that cannot be used" end
  local st = SB.State( ply )
  if ( #st.picks > 0 and not SB.Picked( ply, 1 ) ) then st.picks = {} end
  if ( #st.picks == 0 ) then return SB.Pick( ply, target ) end
  local first = SB.Picked( ply, 1 )
  st.picks = {}
  return fn( first, target )
end

-- reload of the joining tools: take this tool's links off what is aimed at
function SB.ReloadUnlink( ply, tr, kinds )
  if ( #SB.State( ply ).picks > 0 ) then
    SB.ClearPicks( ply )
    return true
  end
  local ent = tr.m_pEnt
  if ( not IsValid( ent ) or ent:entindex() == 0 ) then return false end
  local n = SB.Unlink( ent, kinds )
  return n > 0, n .. " removed"
end

-- button: "left", "right" or "reload". tr is for tests; else where the player looks.
function SB.ToolUse( ply, button, tr )
  if ( not IsValid( ply ) or not ply:IsAlive() ) then return false end
  local st = SB.State( ply )
  local tool = SB.Tools[ st.tool ]
  if ( not tool or not tool[ button ] ) then
    if ( button == "reload" ) then SB.ClearPicks( ply ) end
    return false
  end
  tr = tr or SB.EyeTrace( ply )
  if ( not tr ) then return false end
  local ok, message = tool[ button ]( ply, tr, SB.Config( ply, st.tool ) )
  if ( message ) then UTIL.ClientPrint( ply, 4, message ) end
  stage( ply, st )
  return ok, message
end

-- called by weapon_toolgun
function SandboxToolAttack( ply, button )
  local ok, err = pcall( SB.ToolUse, ply, button )
  if ( not ok ) then print( "sandbox: tool error: " .. tostring( err ) ) end
  return ok and err
end

for _, t in ipairs( SBLists.tools ) do
  include( "toolgun/" .. t.id .. ".lua" )
end
