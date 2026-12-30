-- Explosive props: a tool that gives a prop health. When the health is used up
-- the prop explodes and is gone. This file puts the tool in the menu (server and
-- client need the same list), ../server/explosive_props.lua is what it does.

require( "hook" )

hook.add( "Initialize", "explosive_props_list", function()
  if ( not SBLists or not SBLists.tools or SBFind( SBLists.tools, "explosive" ) ) then return end
  local num = SBSettingTypes.num
  SBLists.tools[ #SBLists.tools + 1 ] = {
    id = "explosive", name = "Explosive prop",
    help = { "Left: give a prop health, it explodes when that runs out" },
    reload = "Reload: make it normal again",
    settings = { num( "health", "Health", 100, 25, 5000, 25 ),
                 num( "damage", "Explosion damage", 150, 25, 500, 25 ) },
  }
end )
