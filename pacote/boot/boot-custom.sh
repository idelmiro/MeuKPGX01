#!/bin/bash
# MeuKPGX01 boot screen. Run by S00bootcustom (the first boot script) as
# "bash /boot/boot-custom.sh start". Draws the console name and a progress
# bar on /dev/fb0 and moves the bar as rcS goes through /etc/init.d
# (it writes each step to /var/run/boot.log). Stops when MinUI starts.
# Sound, in three acts like the PlayStation boot: one low note per bar step
# (the last note heard tells how far the boot got), a "swoosh" only when the
# ROMs card with MinUI is there, and bells when MinUI is up.
[ "$1" = start ] || exit 0
D=/boot/meukpgx01
[ -f $D/tela-boot.argb ] || exit 0
STRIP=30720   # 12 rows x 2560 bytes
SEEK=25       # bar at row 300 = 25 strips

(
	for i in $(seq 1 40); do [ -e /dev/fb0 ] && break; sleep 0.05; done
	echo 0 > /sys/class/graphics/fbcon/cursor_blink 2>/dev/null
	cat $D/tela-boot.argb > /dev/fb0 2>/dev/null
	last=0; n=0; swoosh=""; play=""
	# MinUI's launch.sh creates /tmp/minui_exec; give up after 60 s anyway
	while [ ! -e /tmp/minui_exec ] && [ $n -lt 300 ]; do
		l=$(tail -n 1 /var/run/boot.log 2>/dev/null)
		s=${l##*/S}; s=${s:0:2}
		# S00/S01 set up the sound card and would cut a note: start at S02
		case "$s" in
			00|01) p=$last ;; 0?) p=10 ;; 1?) p=25 ;; 2?) p=40 ;; 3?) p=50 ;; 4?) p=60 ;;
			5?) p=70 ;; 6?|7?|8?) p=80 ;; 9?) p=90 ;; *) p=$last ;;
		esac
		if [ "$p" -gt "$last" ] && [ -f $D/barra-$(printf %03d $p).argb ]; then
			dd if=$D/barra-$(printf %03d $p).argb of=/dev/fb0 bs=$STRIP seek=$SEEK conv=notrunc 2>/dev/null
			# every note up to this step, in order; each one keeps sounding
			# until the next step cuts it, so there is no silent gap
			for q in 10 25 40 50 60 70 80 90; do
				if [ $q -gt $last ] && [ $q -le $p ]; then
					[ -n "$play" ] && kill $play 2>/dev/null
					aplay -q $D/nota-$(printf %03d $q).wav 2>/dev/null & play=$!
					[ $q -lt $p ] && sleep 0.25
				fi
			done
			last=$p
			if [ $p -ge 90 ] && [ -z "$swoosh" ] && [ -f /userdata/roms/minui/kpgx01-boot.sh ]; then
				sleep 0.4   # let the last note be heard before the swoosh
				[ -n "$play" ] && kill $play 2>/dev/null; play=""
				aplay -q $D/swoosh.wav 2>/dev/null; swoosh=1
			fi
		fi
		sleep 0.2; n=$((n+1))
	done
	[ -n "$play" ] && kill $play 2>/dev/null
	if [ -e /tmp/minui_exec ]; then
		[ -z "$swoosh" ] && aplay -q $D/swoosh.wav 2>/dev/null
		aplay -q $D/pronto.wav 2>/dev/null
	fi
) </dev/null >/dev/null 2>&1 &
exit 0
