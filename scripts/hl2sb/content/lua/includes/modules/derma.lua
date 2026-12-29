--===========================================================================--
-- A Derma-style UI library: vgui.Create( "DFrame" ), vgui.Register and the
-- common Derma controls, drawn with surface on the panels of this mod.
--
-- Names, methods and behaviour follow Garry's Mod's public Lua code
-- (Facepunch, garrysmod repository: garrysmod/lua/vgui and lua/derma). This is
-- a smaller reimplementation for Half-Life 2: Sandbox, not a copy of it.
--===========================================================================--

if not _CLIENT or _GAMEUI then return end

include( "derma/core.lua" )
include( "derma/controls.lua" )
include( "derma/text.lua" )
include( "derma/lists.lua" )
include( "derma/dialogs.lua" )
