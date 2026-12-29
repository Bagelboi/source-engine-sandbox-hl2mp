-- copied to lua/entities/lua_test_broken/init.lua for the test run
ENT.__base = "prop_scripted"
ENT.__factory = "CBaseAnimating"
function ENT:Initialize() error("boom_script_initialize") end
function ENT:Think() error("boom_script_think") end
