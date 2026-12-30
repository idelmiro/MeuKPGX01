#!/bin/bash
# MeuKPGX01: power LED on/off.
#   kpgx01-led.sh aplicar    at start: turns the LED off if the user chose so
#   kpgx01-led.sh alternar   Tools > "LED de energia": switches on <-> off
# The choice is kept in .userdata/shared/led-desligado (file exists = off).
# Every switch also writes led-diagnostico.txt next to this script, with
# what the kernel offers for LEDs (to find the right control if the
# generic way below does not reach this console's LED).
DIR=$(cd "$(dirname "$0")" && pwd)
FLAG="$DIR/.userdata/shared/led-desligado"
DIAG="$DIR/led-diagnostico.txt"

# LEDs that are not the power light (card activity, keyboard...)
is_other() { case "$1" in *mmc*|*disk*|*kbd*|*input*|*capslock*|*numlock*|*scrolllock*) return 0 ;; esac; return 1; }

leds() { for l in /sys/class/leds/*; do [ -e "$l/brightness" ] && ! is_other "$(basename "$l")" && echo "$l"; done; }

led_off() {
	for l in $(leds); do
		[ -e "$l/trigger" ] && echo none > "$l/trigger" 2>/dev/null
		echo 0 > "$l/brightness" 2>/dev/null
	done
}
led_on() {
	for l in $(leds); do
		max=$(cat "$l/max_brightness" 2>/dev/null); [ -n "$max" ] || max=1
		[ -e "$l/trigger" ] && echo default-on > "$l/trigger" 2>/dev/null
		echo "$max" > "$l/brightness" 2>/dev/null
	done
}

diagnose() {
	{
		echo "=== LED de energia: $(date)  ação: $1"
		echo "--- /sys/class/leds"
		for l in /sys/class/leds/*; do
			[ -e "$l" ] || { echo "(nenhum)"; break; }
			echo "$(basename "$l"): brilho=$(cat "$l/brightness" 2>/dev/null) max=$(cat "$l/max_brightness" 2>/dev/null) trigger=[$(cat "$l/trigger" 2>/dev/null)]"
		done
		echo "--- /sys/class (classes)"; ls /sys/class 2>&1 | tr '\n' ' '; echo
		echo "--- nomes com 'led' em /sys (até 40)"
		find /sys -maxdepth 6 2>/dev/null | grep -i -E '(^|[/_.:-])(chg)?leds?($|[_.:-])' | head -40
		echo "--- axp"; ls -d /sys/class/axppower* /sys/bus/i2c/devices/*/ 2>/dev/null
		for d in /sys/bus/i2c/devices/*; do echo "$(basename "$d"): $(cat "$d/name" 2>/dev/null)"; ls "$d" 2>/dev/null | tr '\n' ' '; echo; done 2>/dev/null | head -30
		echo "--- gpio"; ls /sys/class/gpio 2>&1 | tr '\n' ' '; echo
		echo "--- sunxi script (sys_config)"; ls /sys/class/script /proc/sunxi* 2>&1 | head
		echo "--- dmesg (led, axp, gpio)"; dmesg 2>/dev/null | grep -i -E 'led|chgled|axp|gpio' | tail -40
	} >> "$DIAG" 2>&1
}

case "$1" in
	aplicar)
		[ -f "$FLAG" ] && led_off
		;;
	alternar)
		mkdir -p "$(dirname "$FLAG")"
		if [ -f "$FLAG" ]; then rm -f "$FLAG"; led_on; diagnose ligar
		else touch "$FLAG"; led_off; diagnose desligar
		fi
		sync
		;;
esac
exit 0
