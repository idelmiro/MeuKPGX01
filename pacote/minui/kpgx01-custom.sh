#!/bin/bash
# KP-GX01: start MinUI at boot (EmulationStation disabled in batocera.conf
# with system.es.atstartup=0). To undo: delete this file and remove that line.
case "$1" in
	start) bash /userdata/roms/minui/kpgx01-boot.sh & ;;
esac
