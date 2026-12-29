-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/light.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.light = {
  left = function( ply, tr, cfg )
    return SB.PlacePart( ply, tr, "light", "light", cfg.model,
                         { color = cfg.color, distance = cfg.distance, brightness = cfg.brightness } )
  end,
  preview = function( ply, tr, cfg ) return SB.PartPreview( "light", tr, cfg.model ) end,
}
