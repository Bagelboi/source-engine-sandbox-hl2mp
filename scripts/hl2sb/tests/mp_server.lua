-- The server end of test_mp.ps1, run on the listen server. "guest" is the player
-- who joined over the network, "host" the one of the listen server.
MPT = MPT or {}

function MPT.check( name, ok, detail )
  print( "MPTR|" .. name .. "|" .. ( ok and "PASS" or "FAIL" ) .. "|" .. tostring( detail or "" ) )
end

function MPT.host() return UTIL.PlayerByIndex( 1 ) end

function MPT.guest()
  for i = 2, gpGlobals.maxClients() do
    local p = UTIL.PlayerByIndex( i )
    if ( IsValid( p ) and p:GetPlayerName() ~= "mpbot" ) then return p end
  end
end

-- both players side by side on open ground
function MPT.place()
  MPT.host():SetAbsOrigin( Vector( -384, -128, 17 ) )
  MPT.guest():SetAbsOrigin( Vector( 0, -128, 17 ) )
end

function MPT.look( ply, pitch, yaw )
  ply:SnapEyeAngles( QAngle( pitch, yaw, 0 ) )
end

function MPT.lookat( ply, pos )
  local d = pos - ply:Weapon_ShootPosition()
  MPT.look( ply, -math.deg( math.atan2( d.z, math.sqrt( d.x * d.x + d.y * d.y ) ) ),
            math.deg( math.atan2( d.y, d.x ) ) )
end

-- the records of a player, of one category if given
function MPT.things( ply, cat )
  SB.Sweep()
  local out, owner = {}, SB.Owner( ply )
  for _, r in ipairs( SB.Records ) do
    if ( r.owner == owner and ( not cat or r.cat == cat or r.kind == cat ) ) then out[ #out + 1 ] = r end
  end
  return out
end

function MPT.count( ply, cat ) return #MPT.things( ply, cat ) end

function MPT.newest( ply, cat )
  local list = MPT.things( ply, cat )
  return list[ #list ] and list[ #list ].ent
end

-- for the client to look there
function MPT.pos( name, ent )
  local v = ent:GetAbsOrigin()
  print( string.format( "MPTPOS|%s|%.0f|%.0f|%.0f", name, v.x, v.y, v.z ) )
end

-- a second player without a second game: limits and undo are per player
function MPT.bot()
  local bot
  for i = 2, gpGlobals.maxClients() do
    local p = UTIL.PlayerByIndex( i )
    if ( IsValid( p ) and p:GetPlayerName() == "mpbot" ) then bot = p end
  end
  if ( not bot ) then return MPT.check( "bot.joined", false ) end
  bot:Spawn()
  bot:SetAbsOrigin( Vector( 384, -128, 17 ) )
  local max = cvar.FindVar( "sbox_maxprops" )
  local old = max:GetString()
  max:SetValue( "2" )
  local made = 0
  for i = 1, 3 do
    MPT.look( bot, 40, i * 60 )
    -- past the delay between two requests
    SB.NextRequest[ bot:entindex() ] = nil
    if ( SB.Request( bot, "spawn prop crate" ) ) then made = made + 1 end
  end
  max:SetValue( old )
  local guests = MPT.count( MPT.guest() )
  MPT.check( "bot.limit_per_player", made == 2, made .. " of 3 made with a limit of 2" )
  SB.Request( bot, "undo" )
  MPT.check( "bot.undo_own_only", MPT.count( bot ) == 1 and MPT.count( MPT.guest() ) == guests,
             "bot " .. MPT.count( bot ) .. ", guest " .. MPT.count( MPT.guest() ) .. " of " .. guests )
end
