-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/elastic.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.elastic = {
  left = function( ply, tr, cfg )
    return SB.TwoPicks( ply, tr, function( a, b )
      local r, why = SB.Link( ply, "elastic", a.ent, b.ent, a.pos, b.pos, nil,
                              { constant = cfg.constant, damping = cfg.damping, width = cfg.width } )
      return r ~= nil, why or "sprung"
    end )
  end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { elastic = true } ) end,
}
