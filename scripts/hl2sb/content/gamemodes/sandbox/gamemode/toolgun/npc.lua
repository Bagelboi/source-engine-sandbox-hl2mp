SB.Tools.npc = {
  left = function( ply, tr, cfg )
    local r, why = SB.SpawnAtAim( ply, "npc", cfg.npc, cfg.weapon )
    return r ~= nil, why
  end,
}
