-- Garry's Job (server): the interviewers. The scripted entity "gj_interviewer"
-- is the brain, an sb_animated figure is what is seen.

require( "hook" )

GJ = GJ or {}
GJ.NPCs = GJ.NPCs or {}

local TICK = 0.05
local HULL_MIN, HULL_MAX = Vector( -10, -10, 0 ), Vector( 10, 10, 52 )
local MOVES_PER_TICK = 3     -- two or three traces each

local spawned = 0

-- NPC memory: one table for all interviewers. A DRAFT on purpose: put whatever
-- they should share in it. "notes" is what the model asks to remember, and the
-- whole table goes into the prompt.
GJ.Memory = GJ.Memory or { notes = {} }

function GJ.NPCAdd( ent )
  spawned = spawned + 1
  local cfg = GJ_CONFIG.npc
  -- personalities in turn from a random start, so a panel is mixed
  GJ.personastart = GJ.personastart or random.RandomInt( 1, #cfg.personalities )
  local at = ( GJ.personastart + spawned - 2 ) % #cfg.personalities + 1
  GJ.NPCs[ #GJ.NPCs + 1 ] = {
    ent = ent, number = spawned,
    name = cfg.names[ ( spawned - 1 ) % #cfg.names + 1 ],
    persona = cfg.personalities[ at ],
    voice = 1,
    emotion = cfg.personalities[ at ].emotion,
    state = "new", wait = 0, face = {},
  }
end

local function trace( from, to, ignore )
  local tr = trace_t()
  UTIL.TraceHull( from, to, HULL_MIN, HULL_MAX, _E.MASK.SOLID, ignore, 0, tr )
  return tr
end

local function groundBelow( pos, ignore, depth )
  local tr = trace_t()
  UTIL.TraceLine( pos + Vector( 0, 0, GJ_CONFIG.npc.step_height ), pos - Vector( 0, 0, depth ),
                  _E.MASK.SOLID, ignore, 0, tr )
  if ( tr.startsolid or tr.fraction >= 1 ) then return nil end
  return tr.endpos
end

-- the first of the candidates the model has
local function sequence( body, names, filter )
  for _, name in ipairs( names or {} ) do
    if ( not filter or filter( name ) ) then
      local seq = body:LookupSequence( name )
      if ( seq >= 0 ) then return seq end
    end
  end
  return nil
end

local function play( npc, kind )
  local seq = sequence( npc.body, GJ_CONFIG.npc.sequences[ kind ] )
  if ( not seq ) then return nil end
  sbox.SetLayer( npc.body, 0, seq )
  return seq
end

local function setState( npc, state, wait )
  npc.state = state
  npc.since = gpGlobals.curtime()
  npc.wait = npc.since + ( wait or 0 )
end

local function idle( npc )
  play( npc, "idle" )
  setState( npc, "idle", random.RandomFloat( 2, 6 ) )
end

local function makeBody( npc )
  local list = {}
  for _, entry in ipairs( GJ_CONFIG.npc.models ) do
    if ( filesystem.FileExists( entry.model, "GAME" ) ) then list[ #list + 1 ] = entry end
  end
  if ( #list == 0 ) then GJ.Log( "no NPC model is installed" ) return false end
  local pick = list[ ( npc.number - 1 ) % #list + 1 ]
  GJ.Precache( pick.model )
  local ent = npc.ent
  local pos = ent:GetAbsOrigin()
  pos = groundBelow( pos, ent, 512 ) or pos
  local body = CreateEntityByName( "sb_animated" )
  if ( not IsValid( body ) ) then return false end
  body:SetModel( pick.model )
  body:SetAbsOrigin( pos )
  body:SetAbsAngles( QAngle( 0, ent:GetAbsAngles().y + 180, 0 ) )
  body:DispatchSpawn()
  if ( not IsValid( body ) ) then return false end
  body:Activate()
  -- kept at once: an error further down must not make a second figure
  npc.body = body
  -- with sb_extras or without: it can be hurt and killed
  sbox.SetHealth( body, GJ_CONFIG.npc.health )
  body.sb_owner = ent.sb_owner
  npc.voice = pick.voice
  idle( npc )
  return true
end

local function removeNPC( i )
  local npc = GJ.NPCs[ i ]
  table.remove( GJ.NPCs, i )
  if ( npc.seat ) then npc.seat.npc = nil npc.seat = nil end
  if ( GJ.NPCRemoved ) then GJ.NPCRemoved( npc ) end
  if ( IsValid( npc.body ) ) then UTIL.Remove( npc.body ) end
  if ( IsValid( npc.ent ) ) then UTIL.Remove( npc.ent ) end
end

-- from the brain's OnRemove
function GJ.NPCEntRemoved( ent )
  if ( GJ.closing ) then return end
  for i = #GJ.NPCs, 1, -1 do
    if ( GJ.NPCs[ i ].ent == ent ) then removeNPC( i ) end
  end
end

-- the figure has no health left: the engine has made the ragdoll and removes
-- the figure after this hook
hook.add( "AnimatedKilled", "garrys_job_npc", function( figure, ragdoll, attacker )
  for i = #GJ.NPCs, 1, -1 do
    local npc = GJ.NPCs[ i ]
    if ( npc.body == figure ) then
      GJ.Tell( npc.name .. " is out of the interview." )
      npc.body = nil
      removeNPC( i )
      if ( IsValid( ragdoll ) ) then
        GJ.After( GJ_CONFIG.npc.ragdoll_seconds, function()
          if ( IsValid( ragdoll ) ) then UTIL.Remove( ragdoll ) end
        end )
      end
    end
  end
end )

local function turn( npc, yaw )
  local now = npc.body:GetAbsAngles().y
  local diff = ( yaw - now + 180 ) % 360 - 180
  local step = 270 * TICK
  if ( math.abs( diff ) > step ) then diff = diff > 0 and step or -step end
  if ( math.abs( diff ) > 0.5 ) then npc.body:SetAbsAngles( QAngle( 0, now + diff, 0 ) ) end
end

-- walking (no path finding) ---------------------------------------------------

local function walkTo( npc, goal, seat )
  local seq = play( npc, "walk" )
  local speed = seq and npc.body:GetSequenceGroundSpeed( seq ) or 0
  if ( speed < 10 or speed > 200 ) then speed = GJ_CONFIG.npc.walk_speed end
  npc.goal, npc.speed, npc.detour, npc.blocked = goal, speed, nil, 0
  npc.best, npc.besttime = math.huge, gpGlobals.curtime()
  if ( seat ) then
    seat.npc = npc.ent
    npc.seat = seat
  end
  setState( npc, "walk" )
end

local function leaveSeat( npc )
  if ( npc.seat ) then npc.seat.npc = nil end
  npc.seat = nil
end

local function giveUp( npc )
  leaveSeat( npc )
  npc.goal = nil
  idle( npc )
end

local function sitDown( npc )
  local floor, forward, yaw = GJ.SeatPoint( npc.seat )
  npc.body:SetAbsOrigin( floor + forward * GJ_CONFIG.seat.npc_forward )
  npc.body:SetAbsAngles( QAngle( 0, yaw, 0 ) )
  local seq = play( npc, "sit_in" )
  setState( npc, "sit_in", seq and npc.body:SequenceDuration( seq ) - 0.05 or 0 )
end

local function seekSeat( npc )
  local pos = npc.body:GetAbsOrigin()
  local seat = GJ.SeatFind( pos, GJ_CONFIG.npc.seek_seat_radius )
  if ( not seat ) then return false end
  local floor, forward = GJ.SeatPoint( seat )
  walkTo( npc, floor + forward * GJ_CONFIG.seat.approach, seat )
  return true
end

local function standUp( npc )
  if ( npc.state ~= "seated" and npc.state ~= "sit_in" ) then return end
  local seq = play( npc, "stand_up" )
  setState( npc, "stand_up", seq and npc.body:SequenceDuration( seq ) - 0.05 or 0 )
end

-- from GJ.SeatRemoved: whoever was on the way to it or in it stands
function GJ.NPCSeatGone( seat )
  for _, npc in ipairs( GJ.NPCs ) do
    if ( npc.seat == seat ) then
      npc.seat, npc.goal = nil, nil
      if ( IsValid( npc.body ) ) then idle( npc ) end
    end
  end
end

local function wander( npc )
  local pos = npc.body:GetAbsOrigin()
  local radius = GJ_CONFIG.npc.wander_radius
  local goal = pos + UTIL.YawToVector( random.RandomFloat( -180, 180 ) ) * random.RandomFloat( radius * 0.3, radius )
  walkTo( npc, goal )
end

local function step( npc )
  local cfg = GJ_CONFIG.npc
  local body, now = npc.body, gpGlobals.curtime()
  local pos = body:GetAbsOrigin()
  local delta = npc.goal - pos
  delta.z = 0
  local dist = delta:Length()
  if ( dist < 8 ) then
    npc.goal = nil
    if ( npc.seat ) then sitDown( npc ) else idle( npc ) end
    return
  end
  -- stuck: no nearer for some seconds
  if ( dist < npc.best - 4 ) then npc.best, npc.besttime = dist, now end
  if ( now - npc.besttime > 4 ) then giveUp( npc ) return end

  local yaw = UTIL.VecToYaw( delta )
  if ( npc.detour and now < npc.detourend ) then yaw = npc.detour end
  local move = math.min( npc.speed * TICK, dist )
  local up = Vector( 0, 0, cfg.step_height )
  local nextpos = pos + UTIL.YawToVector( yaw ) * move
  local blocked = trace( pos + up, nextpos + up, body )
  local ground
  if ( not blocked.startsolid and blocked.fraction >= 1 ) then
    ground = groundBelow( nextpos, body, cfg.max_drop )
  end
  if ( not ground ) then
    -- a wall or an edge: try going round it for a moment, then give up
    npc.blocked = npc.blocked + 1
    if ( npc.blocked > 4 ) then giveUp( npc ) return end
    npc.detour = UTIL.VecToYaw( delta ) + ( npc.blocked % 2 == 0 and -70 or 70 )
    npc.detourend = now + 0.8
    return
  end
  body:SetAbsOrigin( ground )
  turn( npc, yaw )
end

local function behave( npc )
  local now = gpGlobals.curtime()
  local interviewing = GJ.Interviewing and GJ.Interviewing()
  if ( npc.state == "idle" ) then
    if ( npc.talk or interviewing ) then
      local host = GJ.Host()
      if ( host ) then turn( npc, UTIL.VecToYaw( host:GetAbsOrigin() - npc.body:GetAbsOrigin() ) ) end
    end
    if ( now < npc.wait ) then return end
    if ( not seekSeat( npc ) ) then
      if ( npc.talk or interviewing ) then npc.wait = now + 2 else wander( npc ) end
    end
  elseif ( npc.state == "sit_in" and now >= npc.wait ) then
    play( npc, "sit" )
    setState( npc, "seated" )
  elseif ( npc.state == "stand_up" and now >= npc.wait ) then
    if ( npc.seat ) then
      local floor, forward = GJ.SeatPoint( npc.seat )
      npc.body:SetAbsOrigin( floor + forward * GJ_CONFIG.seat.approach )
    end
    leaveSeat( npc )
    idle( npc )
    npc.wait = now + 15           -- not straight back into the chair
  end
end

-- gestures and faces -----------------------------------------------------------

local function upperBody( name )
  local low = name:lower()
  return low:match( "^g_" ) or low:match( "^hg_" ) or low:match( "^b_" )
end

function GJ.NPCGesture( npc, name )
  if ( not IsValid( npc.body ) ) then return end
  if ( name == "take_seat" ) then
    if ( npc.state == "idle" or ( npc.state == "walk" and not npc.seat ) ) then
      if ( not seekSeat( npc ) ) then npc.wait = 0 end
    end
    return
  end
  if ( name == "stand_up" ) then standUp( npc ) return end
  local seated = npc.state == "seated" or npc.state == "sit_in"
  local seq = sequence( npc.body, GJ_CONFIG.npc.gestures[ name ], seated and upperBody or nil )
  if ( not seq ) then return end
  if ( sbox.PlayGesture ) then sbox.PlayGesture( npc.body, seq ) end
end

function GJ.NPCEmotion( npc, name )
  if ( GJ_CONFIG.npc.emotions[ name ] ) then npc.emotion = name end
end

function GJ.NPCDoAll( what )
  for _, npc in ipairs( GJ.NPCs ) do
    if ( GJ_CONFIG.npc.emotions[ what ] ) then GJ.NPCEmotion( npc, what ) else GJ.NPCGesture( npc, what ) end
  end
end

-- the face: the emotion, and on top of it the mouth as open as the audio is loud
local function face( npc )
  local cfg = GJ_CONFIG.npc
  local body = npc.body
  local open = npc.talk and GJ.MouthLevel( npc ) or nil
  if ( open ) then
    npc.mouth = ( npc.mouth or 0 ) + ( open - ( npc.mouth or 0 ) ) * cfg.mouth.smoothing
  else
    npc.mouth = ( npc.mouth or 0 ) * ( 1 - cfg.mouth.smoothing )
  end
  local want = {}
  for flex, weight in pairs( cfg.emotions[ npc.emotion ] or {} ) do want[ flex ] = weight end
  if ( npc.mouth > 0.02 ) then
    for flex, weight in pairs( cfg.mouth.flexes ) do
      want[ flex ] = math.max( want[ flex ] or 0, weight * npc.mouth )
    end
  end
  -- let go of what is no longer posed
  for flex in pairs( npc.face ) do
    if ( not want[ flex ] ) then
      body:SetFlexWeight( flex, nil )
      npc.face[ flex ] = nil
    end
  end
  for flex, weight in pairs( want ) do
    if ( not npc.face[ flex ] or math.abs( npc.face[ flex ] - weight ) > 0.02 ) then
      body:SetFlexWeight( flex, weight )
      npc.face[ flex ] = weight
    end
  end
end

-- the loop ---------------------------------------------------------------------

local nexttick, turnat = 0, 1

local function animate( npc, now, host )
  face( npc )
  if ( host and npc.talk ) then npc.body:SetEyeTarget( host:EyePosition() ) end
end

local function think()
  local now = gpGlobals.curtime()
  if ( now < nexttick ) then return end
  nexttick = now + TICK

  for i = #GJ.NPCs, 1, -1 do
    local npc = GJ.NPCs[ i ]
    -- the figure is not a scripted entity: the remover tool takes it without a word
    if ( npc.body and not IsValid( npc.body ) ) then
      removeNPC( i )
    elseif ( not npc.body and not makeBody( npc ) ) then
      removeNPC( i )
    end
  end

  local moves, count, host = 0, #GJ.NPCs, GJ.Host()
  for k = 0, count - 1 do
    local npc = GJ.NPCs[ ( turnat + k - 1 ) % count + 1 ]
    if ( npc.state == "walk" ) then
      if ( moves < MOVES_PER_TICK ) then
        moves = moves + 1
        GJ.Safe( step, npc )
      end
    else
      GJ.Safe( behave, npc )
    end
    GJ.Safe( animate, npc, now, host )
  end
  turnat = turnat + 1
end

hook.add( "Think", "garrys_job_npc", function() GJ.Safe( think ) end )
