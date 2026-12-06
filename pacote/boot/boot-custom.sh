#!/bin/bash
# MeuKPGX01 boot screen. Run by S00bootcustom (the first boot script) as
# "bash /boot/boot-custom.sh start". Draws the system name and a progress
# bar on /dev/fb0 and moves the bar as rcS goes through /etc/init.d
# (it writes each step to /var/run/boot.log). Stops when MinUI starts.
# Before that it checks the ROMs partition (FAT) and fixes it if needed.
# While booting it also keeps the backlight at the level it had when its
# driver appeared, so the brightness does not jump until MinUI sets its own.
[ "$1" = start ] || exit 0
D=/boot/meukpgx01
[ -f $D/tela-boot.argb ] || exit 0
STRIP=30720   # 12 rows x 2560 bytes
SEEK=25       # bar at row 300 = 25 strips (+40 strips = 480 rows on page 2)
BL=/sys/class/backlight/sunxi-backlight/brightness
LOG=/tmp/kpgx01-tela-boot.log

(
	up() { cut -d' ' -f1 /proc/uptime; }
	for i in $(seq 1 40); do [ -e /dev/fb0 ] && break; sleep 0.05; done
	echo 0 > /sys/class/graphics/fbcon/cursor_blink 2>/dev/null
	# diagnosis: what u-boot left on the screen, and the panning offset
	dd if=/dev/fb0 of=/tmp/kpgx01-fb-uboot.raw bs=2560 count=480 2>/dev/null
	echo "$(up) fb0 $(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null) pan $(cat /sys/class/graphics/fb0/pan 2>/dev/null)" >> $LOG
	# Draw on the hidden second page (rows 480-959) and only then show it, so
	# the picture appears at once instead of being painted top to bottom.
	# Without a second page (or if panning fails), draw on the visible one.
	PAN=/sys/class/graphics/fb0/pan
	FBSEEK=0
	if [ "$(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null)" = "640,960" ]; then
		dd if=$D/tela-boot.argb of=/dev/fb0 bs=2560 seek=480 conv=notrunc 2>/dev/null
		echo 0,480 > $PAN 2>/dev/null
		if [ "$(cat $PAN 2>/dev/null)" = "0,480" ]; then FBSEEK=40; else echo 0,0 > $PAN 2>/dev/null; fi
	fi
	[ $FBSEEK = 0 ] && cat $D/tela-boot.argb > /dev/fb0 2>/dev/null
	echo "$(up) frame drawn (page $((FBSEEK/40)))" >> $LOG
	last=0; n=0; b0=""
	# MinUI's launch.sh creates /tmp/minui_exec; give up after 60 s anyway
	while [ ! -e /tmp/minui_exec ] && [ $n -lt 300 ]; do
		l=$(tail -n 1 /var/run/boot.log 2>/dev/null)
		s=${l##*/S}; s=${s:0:1}
		case "$s" in
			0) p=10 ;; 1) p=25 ;; 2) p=40 ;; 3) p=50 ;; 4) p=60 ;;
			5) p=70 ;; 6|7|8) p=80 ;; 9) p=90 ;; *) p=$last ;;
		esac
		if [ "$p" -gt "$last" ] && [ -f $D/barra-$(printf %03d $p).argb ]; then
			dd if=$D/barra-$(printf %03d $p).argb of=/dev/fb0 bs=$STRIP seek=$((SEEK+FBSEEK)) conv=notrunc 2>/dev/null
			last=$p
		fi
		if [ -f $BL ]; then
			v=$(cat $BL)
			if [ -z "$b0" ]; then
				b0=$v; echo "$(up) backlight appeared at $v (max $(cat ${BL%/*}/max_brightness))" >> $LOG
			elif [ "$v" != "$b0" ]; then
				echo "$(up) backlight changed to $v by ${l##*/}, back to $b0" >> $LOG
				echo $b0 > $BL
			fi
		fi
		# keep showing the second page if something moved the panning back
		if [ $FBSEEK != 0 ] && [ "$(cat $PAN 2>/dev/null)" != "0,480" ] && [ ! -e /tmp/minui_exec ]; then
			echo "$(up) pan moved to $(cat $PAN), back to 0,480" >> $LOG
			echo 0,480 > $PAN 2>/dev/null
		fi
		sleep 0.2; n=$((n+1))
	done
	echo "$(up) minui started" >> $LOG
) </dev/null >/dev/null 2>&1 &

# Check the ROMs partition before S11share mounts it: a card pulled out or a
# forced power-off can leave the FAT broken, and the kernel then puts it in
# read-only mode, so MinUI could not save anything.
ROMSDEV=/dev/mmcblk0p7
# A card written with balenaEtcher (or similar) has a 1 GB games partition and
# the rest of the card unused: grow it to the whole card (first boot only;
# may restart the console once). Log in /tmp/kpgx01-expandir.log.
[ -f $D/expandir-jogos.sh ] && bash $D/expandir-jogos.sh mmcblk0 7
if [ -b $ROMSDEV ] && [ -x /sbin/fsck.fat ]; then
	t0=$(cut -d' ' -f1 /proc/uptime)
	/sbin/fsck.fat -a $ROMSDEV > /tmp/kpgx01-fsck.log 2>&1
	echo "$t0 fsck rc=$? until $(cut -d' ' -f1 /proc/uptime)" >> $LOG
fi
exit 0
