-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/weld.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.weld = {
  left = function( ply, tr, cfg )
    return SB.TwoPicks( ply, tr, function( a, b )
      local r, why = SB.Link( ply, "weld", a.ent, b.ent, a.pos, b.pos, nil,
                              { forcelimit = cfg.forcelimit, nocollide = cfg.nocollide } )
      return r ~= nil, why or "welded"
    end )
  end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { weld = true } ) end,
}
