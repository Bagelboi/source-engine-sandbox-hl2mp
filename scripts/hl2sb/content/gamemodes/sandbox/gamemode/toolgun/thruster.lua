-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/thruster.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.thruster = {
  left = function( ply, tr, cfg )
    -- pushes into the face it is on
    return SB.PlacePart( ply, tr, "thruster", "thruster", cfg.model, { force = cfg.force },
                         { needstarget = true, direction = -tr.normal } )
  end,
  preview = function( ply, tr, cfg ) return SB.PartPreview( "thruster", tr, cfg.model ) end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { thruster = true } ) end,
}
