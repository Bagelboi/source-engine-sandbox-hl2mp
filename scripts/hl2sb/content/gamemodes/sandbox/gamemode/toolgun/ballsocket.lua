-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/ballsocket.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.ballsocket = {
  left = function( ply, tr, cfg )
    return SB.TwoPicks( ply, tr, function( a, b )
      local r, why = SB.Link( ply, "ballsocket", a.ent, b.ent, a.pos, a.pos, nil, { nocollide = cfg.nocollide } )
      return r ~= nil, why or "joined"
    end )
  end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { ballsocket = true } ) end,
}
