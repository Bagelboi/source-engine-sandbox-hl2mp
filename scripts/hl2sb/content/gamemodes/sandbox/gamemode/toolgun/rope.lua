-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/rope.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.rope = {
  left = function( ply, tr, cfg )
    return SB.TwoPicks( ply, tr, function( a, b )
      local r, why = SB.Link( ply, "rope", a.ent, b.ent, a.pos, b.pos, nil,
                              { addlength = cfg.addlength, rigid = cfg.rigid, width = cfg.width } )
      return r ~= nil, why or "roped"
    end )
  end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { rope = true } ) end,
}
