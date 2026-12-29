-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/dynamite.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.dynamite = {
  left = function( ply, tr, cfg )
    return SB.PlacePart( ply, tr, "dynamite", "dynamite", cfg.model, { damage = cfg.damage } )
  end,
  preview = function( ply, tr, cfg ) return SB.PartPreview( "dynamite", tr, cfg.model ) end,
}
