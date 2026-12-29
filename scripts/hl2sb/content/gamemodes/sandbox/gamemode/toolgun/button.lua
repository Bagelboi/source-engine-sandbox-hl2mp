-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/button.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.button = {
  left = function( ply, tr, cfg )
    return SB.PlacePart( ply, tr, "button", "button", cfg.model, { target = cfg.target } )
  end,
  preview = function( ply, tr, cfg ) return SB.PartPreview( "button", tr, cfg.model ) end,
}
