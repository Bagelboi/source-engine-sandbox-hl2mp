-- font.lua, which loads just before this, replaces surface.CreateFont: give it
-- back the named fonts of the Derma library
if _CLIENT and derma then derma.HookCreateFont() end
