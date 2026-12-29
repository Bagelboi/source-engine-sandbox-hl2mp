// the networked billboard text, see game/server/hl2sb/sb_text3d.cpp
#ifndef SB_TEXT3D_SHARED_H
#define SB_TEXT3D_SHARED_H

#define SB_TEXT3D_LENGTH	512		// bytes with the zero
#define SB_TEXT3D_MAX		64		// texts on a map

enum
{
	SB_TEXT3D_FIXED = 0,	// the angle given
	SB_TEXT3D_BILLBOARD,	// turned to each viewer
	SB_TEXT3D_UPRIGHT,		// turned to each viewer around the vertical axis only
};

// the fonts, by number on the network and by name in Lua
#define SB_TEXT3D_FONTS		4
static const char *const g_SBText3DFontNames[SB_TEXT3D_FONTS + 1] = { "default", "bold", "mono", "title", 0 };

#endif // SB_TEXT3D_SHARED_H
