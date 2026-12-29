-- The client end of test_mp.ps1, run on the game that joined.
MPT = MPT or {}

function MPT.check( name, ok, detail )
  print( "MPTR|" .. name .. "|" .. ( ok and "PASS" or "FAIL" ) .. "|" .. tostring( detail or "" ) )
end

-- whether this game has a prop or an NPC at a point, seen from just above it
function MPT.see( name, x, y, z )
  local ply = UTIL.PlayerByIndex( engine.GetLocalPlayer() )
  local tr = trace_t()
  UTIL.TraceLine( Vector( x, y, z + 80 ), Vector( x, y, z - 8 ), _E.MASK.SOLID, ply, 0, tr )
  local e = tr.m_pEnt
  MPT.check( name, IsValid( e ) and e:entindex() ~= 0, IsValid( e ) and e:GetClassname() )
end

function MPT.joined( name )
  local mode = cvar.FindVar( "gamemode" ):GetString()
  MPT.check( name, mode == "sandbox" and gBuildMenuInterface ~= nil and engine.GetLocalPlayer() > 1,
             mode .. ", player " .. engine.GetLocalPlayer() )
end
