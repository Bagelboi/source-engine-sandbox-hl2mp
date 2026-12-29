-- The tool gun. What it does is in the gamemode (toolgun.lua and toolgun/); the
-- menu chooses the tool.

SWEP.printname       = "Tool Gun"
SWEP.viewmodel       = "models/weapons/v_357.mdl"
SWEP.playermodel     = "models/weapons/w_357.mdl"
SWEP.anim_prefix     = "python"
SWEP.bucket          = 5
SWEP.bucket_position = 3

-- a gun without ammunition never fires: one round that is never used
SWEP.clip_size       = 1
SWEP.default_clip    = 1
SWEP.primary_ammo    = "None"
SWEP.secondary_ammo  = "None"

SWEP.SoundData       = { empty = "Weapon_Pistol.Empty", single_shot = "Weapon_Pistol.Single" }

local ACT_VM_PRIMARYATTACK, ACT_VM_DRAW = 180, 171
local PLAYER_ATTACK1 = 5

local IN_ATTACK, IN_ATTACK2 = 1, 2048
local band = require( "bit" ).band

-- One click, one action: the engine calls the attacks again and again while
-- the button is held.
local function fire( self, button )
  local pPlayer = self:GetOwner()
  if ( ToBaseEntity( pPlayer ) == NULL ) then return end
  if ( self[ "held_" .. button ] ) then return end
  self[ "held_" .. button ] = true
  self.m_flNextPrimaryAttack = gpGlobals.curtime() + 0.2
  self.m_flNextSecondaryAttack = gpGlobals.curtime() + 0.2
  self:SendWeaponAnim( ACT_VM_PRIMARYATTACK )
  pPlayer:SetAnimation( PLAYER_ATTACK1 )
  if ( not _CLIENT and SandboxToolAttack ) then
    if ( SandboxToolAttack( pPlayer, button ) ) then self:WeaponSound( 1 ) end
  end
end

-- sees the buttons let go; returning nothing lets the engine carry on
function SWEP:ItemPostFrame()
  local pPlayer = self:GetOwner()
  if ( ToBaseEntity( pPlayer ) == NULL ) then return end
  local buttons = pPlayer.m_nButtons
  if ( band( buttons, IN_ATTACK ) == 0 ) then self.held_left = false end
  if ( band( buttons, IN_ATTACK2 ) == 0 ) then self.held_right = false end
end

function SWEP:PrimaryAttack() fire( self, "left" ) end
function SWEP:SecondaryAttack() fire( self, "right" ) end

-- called for as long as the key is held: act once
function SWEP:Deploy()
  self.held_left, self.held_right = false, false
end

function SWEP:Reload()
  local now = gpGlobals.curtime()
  if ( now < ( self.nextReload or 0 ) and ( self.nextReload or 0 ) - now < 1 ) then
    self.nextReload = now + 0.2
    return false
  end
  self.nextReload = now + 0.2
  local pPlayer = self:GetOwner()
  if ( not _CLIENT and SandboxToolAttack and ToBaseEntity( pPlayer ) ~= NULL ) then
    SandboxToolAttack( pPlayer, "reload" )
  end
  return false
end

function SWEP:GetDrawActivity()
  return ACT_VM_DRAW
end
