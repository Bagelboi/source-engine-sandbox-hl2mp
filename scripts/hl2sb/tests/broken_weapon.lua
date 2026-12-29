-- copied to lua/weapons/lua_test_badweapon/init.lua and cl_init.lua
SWEP.viewmodel = "models/weapons/v_pistol.mdl"
SWEP.playermodel = "models/weapons/w_pistol.mdl"
SWEP.clip_size = 5
SWEP.primary_ammo = "Pistol"
function SWEP:Initialize() error("boom_script_weapon") end
function SWEP:Deploy() error("boom_script_deploy") end
