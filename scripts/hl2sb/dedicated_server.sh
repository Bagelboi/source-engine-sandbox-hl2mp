#!/bin/sh
# A sandbox server without a game window. Type commands in its terminal, "quit" ends
# it. Extra options can be added, for example
#   ./dedicated_server.sh +map sb_wasteland +sv_password secret
cd "$(dirname "$(readlink -f "$0")")" || exit 1
if [ ! -e bin_dedicated/libdedicated.so ]; then
	echo "No bin_dedicated folder here: build the dedicated server first, see README.md" >&2
	exit 1
fi
export LD_LIBRARY_PATH="$PWD/bin_dedicated${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
case " $* " in
	*" +map "*) ;;
	*) set -- "$@" +map sb_field ;;
esac
exec ./dedicated_launcher -game hl2sb -console +sv_lan 1 +maxplayers 8 +gamemode sandbox "$@"
