-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/wheel.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.wheel = {
  left = function( ply, tr, cfg )
    return SB.PlacePart( ply, tr, "wheel", "wheel", cfg.model, { torque = cfg.torque, reverse = cfg.reverse },
                         { needstarget = true } )
  end,
  preview = function( ply, tr, cfg ) return SB.PartPreview( "wheel", tr, cfg.model ) end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { wheel = true } ) end,
}
