-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/axis.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.axis = {
  left = function( ply, tr, cfg )
    return SB.TwoPicks( ply, tr, function( a, b )
      -- the hinge is where the first click was and turns about that face
      local r, why = SB.Link( ply, "axis", a.ent, b.ent, a.pos, a.pos, a.normal,
                              { friction = cfg.friction, nocollide = cfg.nocollide } )
      return r ~= nil, why or "hinged"
    end )
  end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { axis = true } ) end,
}
