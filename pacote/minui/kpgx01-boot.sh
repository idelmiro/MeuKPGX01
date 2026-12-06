#!/bin/bash
# Called at boot by /userdata/system/custom.sh. Starts MinUI instead of
# EmulationStation. When MinUI is left (Tools > Voltar ao EmulationStation)
# or fails to start, EmulationStation is started as a fallback.
# On the MeuKPGX01 image EmulationStation is removed: MinUI is restarted
# instead, and the console powers off if it keeps failing.
# Escape hatch: create the file roms/minui/usar-emulationstation on the PC.
MINUI=/userdata/roms/minui
exec > $MINUI/kpgx01-boot.log 2>&1
echo "boot start $(date)"
# boot timing: per-script times written by rcS, kernel time and uptime
{
	echo "uptime ao chegar no MinUI: $(cut -d' ' -f1 /proc/uptime) s"
	echo "--- rcS (/var/run/boot.log)"; cat /var/run/boot.log 2>/dev/null
	echo "--- kernel"; dmesg 2>/dev/null | grep -E "Freeing|init|mmc0|Run /|Kernel command" | head -20
	echo "--- dmesg fim"; dmesg 2>/dev/null | tail -5
	echo "--- tela de boot"; cat /tmp/kpgx01-tela-boot.log 2>/dev/null
	echo "--- fsck ROMs"; cat /tmp/kpgx01-fsck.log 2>/dev/null
	echo "--- partição de jogos"; cat /tmp/kpgx01-expandir.log 2>/dev/null
	echo "--- montagens"; grep mmcblk0p7 /proc/mounts
} > $MINUI/boot-tempos.txt 2>&1
# the games partition is grown only once: keep that log
[ -s /tmp/kpgx01-expandir.log ] && cat /tmp/kpgx01-expandir.log >> $MINUI/.expandir-jogos.log
cp /tmp/kpgx01-fb-uboot.raw $MINUI/ 2>/dev/null

HAS_ES=0
command -v emulationstation-standalone >/dev/null 2>&1 && [ -x /usr/bin/emulationstation ] && HAS_ES=1

run_minui() {
	# wait for the joypad daemon (S60sunxi-joypad) to create its device
	for i in $(seq 1 50); do grep -q "sunxi-joypad" /proc/bus/input/devices && break; sleep 0.2; done
	T0=$(date +%s)
	bash $MINUI/kpgx01-run.sh
	echo "minui ended after $(( $(date +%s) - T0 ))s"
}

if [ "$HAS_ES" = 1 ]; then
	if [ ! -f "$MINUI/usar-emulationstation" ] && [ -f "$MINUI/.system/kpgx01/bin/minui.elf" ]; then
		run_minui
	fi
	[ -f /tmp/kpgx01-poweroff ] && exit 0
	echo "starting emulationstation $(date)"
	. /etc/profile.d/xdg.sh 2>/dev/null
	. /etc/profile.d/dbus.sh 2>/dev/null
	emulationstation-standalone &
	exit 0
fi

# no EmulationStation: MinUI is the only interface
for try in 1 2 3; do
	run_minui
	[ -f /tmp/kpgx01-poweroff ] && break
	echo "restarting minui (try $try)"
	sleep 1
done
echo "minui keeps failing, powering off $(date)"
sync
poweroff
