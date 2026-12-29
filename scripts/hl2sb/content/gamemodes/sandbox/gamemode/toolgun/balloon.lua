-- Behaviour follows gmod's gamemodes/sandbox/entities/weapons/gmod_tool/stools/balloon.lua,
-- Facepunch/garrysmod, commit 48bccb3.

SB.Tools.balloon = {
  left = function( ply, tr, cfg )
    local target = SB.Target( tr )
    if ( not target ) then return false, "that cannot be used" end
    -- the balloon starts above the point, the rope reaches down to it
    local up = { m_pEnt = tr.m_pEnt, endpos = tr.endpos, normal = Vector( 0, 0, 1 ) }
    local info = SB.Entry( "balloon", cfg.model )
    if ( not info ) then return false, "unknown model" end
    local pos = tr.endpos + Vector( 0, 0, info.out )
    local group = SB.NewGroup()
    local r, why = SB.SpawnObject( ply, "balloon", cfg.model, pos, QAngle( 0, 0, 0 ), { group = group } )
    if ( not r ) then return false, why end
    local l, lwhy = SB.Link( ply, "balloon", target.ent, r.ent, target.pos, pos, nil,
                             { lift = cfg.lift, length = cfg.length, color = cfg.color }, { group = group, owns = true } )
    if ( not l ) then
      SB.Remove( r )
      return false, lwhy
    end
    return true
  end,
  preview = function( ply, tr, cfg ) return SB.PartPreview( "balloon", tr, cfg.model ) end,
}
