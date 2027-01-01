#!/bin/sh
# Starts Half-Life 2: Sandbox.
#   ./play_sandbox.sh                        sb_field in a 1280x720 window
#   MAP=sb_wasteland ./play_sandbox.sh       another map (MAP= for the main menu)
#   ./play_sandbox.sh -fullscreen -w 1920 -h 1080    extra options go to the game
cd "$(dirname "$(readlink -f "$0")")" || exit 1

# the renderer needs GLX: it crashes at startup on native Wayland
export SDL_VIDEODRIVER=x11

MAP=${MAP-sb_field}
[ "$#" -eq 0 ] && set -- -windowed -w 1280 -h 720
[ -n "$MAP" ] && set -- "$@" +map "$MAP"

exec ./hl2_launcher -game hl2sb -novid -console "$@"
