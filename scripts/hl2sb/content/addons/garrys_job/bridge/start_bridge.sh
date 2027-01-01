#!/bin/sh
# Ctrl+C stops it
exec python3 -u "$(dirname "$(readlink -f "$0")")/garrys_job_bridge.py" "$@"
