-- Example scripted weapon. Edit and reload the map, nothing to compile.
--   sv_cheats 1
--   give weapon_example
-- Fields left out come from lua/weapons/weapon_hl2mpbase_scriptedweapon.

SWEP.printname       = "Example Blaster"
SWEP.viewmodel       = "models/weapons/v_pistol.mdl"
SWEP.playermodel     = "models/weapons/w_pistol.mdl"
SWEP.anim_prefix     = "pistol"
SWEP.bucket          = 1
SWEP.bucket_position = 4

SWEP.clip_size       = 30
SWEP.default_clip    = 30
SWEP.primary_ammo    = "Pistol"
SWEP.secondary_ammo  = "None"
SWEP.damage          = 20

SWEP.SoundData       = { empty = "Weapon_Pistol.Empty", single_shot = "Weapon_Pistol.Single" }

local DELAY  = 0.12   -- seconds between shots
local SHOTS  = 3      -- bullets for each round
local SPREAD = 0.04

local ACT_VM_PRIMARYATTACK, ACT_VM_RELOAD, ACT_VM_DRAW = 180, 182, 171
local PLAYER_ATTACK1 = 5

-- This runs on the server and, to predict it, on the client of the owner.
function SWEP:PrimaryAttack()
  local pPlayer = self:GetOwner()
  if ( ToBaseEntity( pPlayer ) == NULL ) then return end

  if ( self.m_iClip1 <= 0 ) then
    self:Reload()
    return
  end

  self:WeaponSound( 1 )
  self:SendWeaponAnim( ACT_VM_PRIMARYATTACK )
  pPlayer:DoMuzzleFlash()
  pPlayer:SetAnimation( PLAYER_ATTACK1 )

  self.m_flNextPrimaryAttack = gpGlobals.curtime() + DELAY
  self.m_iClip1 = self.m_iClip1 - 1

  pPlayer:FireBullets( {
    m_iShots = SHOTS,
    m_vecSrc = pPlayer:Weapon_ShootPosition(),
    m_vecDirShooting = pPlayer:GetAutoaimVector( 0.08715574274766 ),
    m_vecSpread = Vector( SPREAD, SPREAD, SPREAD ),
    m_iAmmoType = self.m_iPrimaryAmmoType,
    m_pAttacker = pPlayer,
  } )

  pPlayer:ViewPunch( QAngle( -1, random.RandomFloat( -1, 1 ), 0 ) )
end

function SWEP:Reload()
  return self:DefaultReload( self:GetMaxClip1(), self:GetMaxClip2(), ACT_VM_RELOAD )
end

function SWEP:GetDrawActivity()
  return ACT_VM_DRAW
end
