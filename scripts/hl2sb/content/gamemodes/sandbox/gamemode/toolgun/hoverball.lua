-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/hoverball.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.hoverball = {
  left = function( ply, tr, cfg )
    return SB.PlacePart( ply, tr, "hoverball", "hover", cfg.model, { height = cfg.height } )
  end,
  preview = function( ply, tr, cfg ) return SB.PartPreview( "hoverball", tr, cfg.model ) end,
}
