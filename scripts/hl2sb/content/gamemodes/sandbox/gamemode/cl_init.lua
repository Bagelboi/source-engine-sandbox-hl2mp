--========== Copyleft © 2010, Team Sandbox, Some rights reserved. ===========--
--
-- Purpose:
--
--===========================================================================--

if ( not bit ) then
  require( "bit" )
end

include( "shared.lua" )
include( "in_main.lua" )
include( "spawnlists.lua" )
include( "scripted_controls/buildmenu.lua" )
include( "spawnlists_gmod.lua" )
include( "scripted_controls/proptree.lua" )
include( "scripted_controls/animlist.lua" )
include( "cl_toolhud.lua" )

local bor = bit.bor
local FONTFLAG_ANTIALIAS = _E.FONTFLAG.ANTIALIAS
local FONTFLAG_ADDITIVE = _E.FONTFLAG.ADDITIVE
local FONTFLAG_CUSTOM = _E.FONTFLAG.CUSTOM

-- hooks on "Think" are only called if the gamemode has the function
function GM:Think()
  SBAnim.Think()
end

function GM:CreateDefaultPanels()
  SBAnim.Create( VGui_GetClientLuaRootPanel() )
  gBuildMenuInterface = vgui.CBuildMenu( VGui_GetClientLuaRootPanel(), "build" )

  gBuildMenuInterface.m_hFonts.title = surface.CreateFont()
  surface.SetFontGlyphSet( gBuildMenuInterface.m_hFonts.title, "Verdana",
    math.floor( 18 * UTIL.ScreenHeight() / 480 ), 600, 0, 0, FONTFLAG_ANTIALIAS )

  surface.AddCustomFontFile( "DIN-Light", "gamemodes/sandbox/content/resource/DINLi.ttf" )

  gBuildMenuInterface.m_hFonts[ "BuildMenuTextLarge" ] = surface.CreateFont()
  surface.SetFontGlyphSet(
    gBuildMenuInterface.m_hFonts[ "BuildMenuTextLarge" ],
    "DIN-Light",
    64,
    0,
    0,
    0,
    bor( FONTFLAG_ANTIALIAS, FONTFLAG_ADDITIVE, FONTFLAG_CUSTOM )
  )
  gBuildMenuInterface.m_hFonts[ "BuildMenuTextLargeSelected" ] = surface.CreateFont()
  surface.SetFontGlyphSet(
    gBuildMenuInterface.m_hFonts[ "BuildMenuTextLargeSelected" ],
    "DIN-Light",
    64,
    0,
    5,
    2,
    bor( FONTFLAG_ANTIALIAS, FONTFLAG_ADDITIVE, FONTFLAG_CUSTOM )
  )
end
