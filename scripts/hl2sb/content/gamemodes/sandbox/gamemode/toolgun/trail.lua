-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/trails.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.trail = {
  left = function( ply, tr, cfg )
    local target = SB.Target( tr )
    if ( not target or not target.ent ) then return false, "put it on a thing" end
    SB.Unlink( target.ent, { trail = true } )
    local ent = target.ent
    local r, why = SB.Link( ply, "trail", ent, nil, ent:WorldSpaceCenter(), Vector( 0, 0, 0 ), nil,
                            { color = cfg.color, width = cfg.width, life = cfg.life } )
    return r ~= nil, why
  end,
  reload = function( ply, tr ) return SB.ReloadUnlink( ply, tr, { trail = true } ) end,
}
