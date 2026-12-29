-- The tool gun's text on the HUD: the tool, what to do now, and reload.

require( "hook" )
require( "surface" )

local font
local ScreenWidth = UTIL.ScreenWidth
local ScreenHeight = UTIL.ScreenHeight

local function line( text, y, r, g, b )
  surface.DrawSetTextColor( 0, 0, 0, 255 )
  surface.DrawSetTextPos( 17, y + 1 )
  surface.DrawPrintText( text )
  surface.DrawSetTextColor( r, g, b, 255 )
  surface.DrawSetTextPos( 16, y )
  surface.DrawPrintText( text )
end

-- what the HUD shows now: tool name and help, or nil without the gun in hand
function SBToolHud()
  local ply = _R.CBasePlayer.GetLocalPlayer()
  if ( not IsValid( ply ) or not ply:IsAlive() ) then return nil end
  local weapon = ply:GetActiveWeapon()
  if ( not IsValid( weapon ) or weapon:GetClassname() ~= "weapon_toolgun" ) then return nil end
  local tool = SBFind( SBLists.tools, SBMenu.tool )
  if ( not tool ) then return nil end
  local stage = math.max( 0, weapon.m_iClip2 )
  return tool.name, tool.help[ stage + 1 ] or tool.help[ 1 ], tool.reload
end

hook.add( "HudViewportPaint", "sb_toolhud", function()
  local name, help, reload = SBToolHud()
  if ( not name or ( gBuildMenuInterface and gBuildMenuInterface:IsVisible() ) ) then return end
  if ( not font ) then
    font = surface.CreateFont()
    surface.SetFontGlyphSet( font, "Verdana", math.floor( 13 * ScreenHeight() / 480 ), 600, 0, 0, 16 )
  end
  surface.DrawSetTextFont( font )
  local tall = surface.GetFontTall( font ) + 2
  local y = math.floor( ScreenHeight() * 0.25 )
  line( "Tool: " .. name, y, 255, 180, 60 )
  line( help, y + tall, 255, 255, 255 )
  if ( reload ) then line( reload, y + 2 * tall, 200, 200, 200 ) end
end )
