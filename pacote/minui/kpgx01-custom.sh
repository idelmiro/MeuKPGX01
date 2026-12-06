#!/bin/bash
# KP-GX01: start MinUI at boot (EmulationStation disabled in batocera.conf
# with system.es.atstartup=0). To undo: delete this file and remove that line.
# If the ROMs card (where MinUI lives) is missing, play the error sound.
case "$1" in
	start)
		if [ -f /userdata/roms/minui/kpgx01-boot.sh ]; then
			bash /userdata/roms/minui/kpgx01-boot.sh &
		else
			(
				for i in 1 2 3; do aplay -q /boot/meukpgx01/erro-roms.wav 2>/dev/null; sleep 1; done
				if [ -x /usr/bin/emulationstation ]; then
					emulationstation-standalone &
				else
					sleep 60; poweroff
				fi
			) &
		fi
		;;
esac
