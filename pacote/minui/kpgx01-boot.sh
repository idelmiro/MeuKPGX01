#!/bin/bash
# Called at boot by /userdata/system/custom.sh. Starts MinUI instead of
# EmulationStation. When MinUI is left (Tools > Voltar ao EmulationStation)
# or fails to start, EmulationStation is started as a fallback.
# Escape hatch: create the file roms/minui/usar-emulationstation on the PC.
MINUI=/userdata/roms/minui
exec > $MINUI/kpgx01-boot.log 2>&1
echo "boot start $(date)"

if [ ! -f "$MINUI/usar-emulationstation" ] && [ -x "$MINUI/.system/kpgx01/bin/minui.elf" -o -f "$MINUI/.system/kpgx01/bin/minui.elf" ]; then
	# wait for the joypad daemon (S60sunxi-joypad) to create its device
	for i in $(seq 1 50); do grep -q "sunxi-joypad" /proc/bus/input/devices && break; sleep 0.2; done
	T0=$(date +%s)
	bash $MINUI/kpgx01-run.sh
	echo "minui ended after $(( $(date +%s) - T0 ))s"
fi

echo "starting emulationstation $(date)"
. /etc/profile.d/xdg.sh 2>/dev/null
. /etc/profile.d/dbus.sh 2>/dev/null
emulationstation-standalone &
