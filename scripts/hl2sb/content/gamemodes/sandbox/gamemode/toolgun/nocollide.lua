-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/nocollide.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.nocollide = {
  left = function( ply, tr )
    return SB.TwoPicks( ply, tr, function( a, b )
      local r, why = SB.Link( ply, "nocollide", a.ent, b.ent, a.pos, b.pos )
      return r ~= nil, why or "they no longer collide"
    end )
  end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { nocollide = true } ) end,
}
