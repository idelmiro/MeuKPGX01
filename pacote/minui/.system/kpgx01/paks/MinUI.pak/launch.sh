#!/bin/sh
# MinUI main loop for KNUP KP-GX01 (test build, started from the Ports menu)

export PLATFORM="kpgx01"
export SDCARD_PATH="/mnt/sdcard"
export BIOS_PATH="$SDCARD_PATH/Bios"
export SAVES_PATH="$SDCARD_PATH/Saves"
export CHEATS_PATH="$SDCARD_PATH/Cheats"
export SYSTEM_PATH="$SDCARD_PATH/.system/$PLATFORM"
export CORES_PATH="/usr/lib/libretro"
export USERDATA_PATH="$SDCARD_PATH/.userdata/$PLATFORM"
export SHARED_USERDATA_PATH="$SDCARD_PATH/.userdata/shared"
export LOGS_PATH="$USERDATA_PATH/logs"
export DATETIME_PATH="$SHARED_USERDATA_PATH/datetime.txt"
export SDL_AUDIODRIVER=alsa

export PATH=$SYSTEM_PATH/bin:$PATH
export LD_LIBRARY_PATH=$SYSTEM_PATH/lib:$LD_LIBRARY_PATH

mkdir -p "$LOGS_PATH" "$CHEATS_PATH" "$SHARED_USERDATA_PATH/.minui"
POWEROFF_DELAY_PATH="$SHARED_USERDATA_PATH/poweroff-delay-sec"
[ -f "$POWEROFF_DELAY_PATH" ] || echo 120 > "$POWEROFF_DELAY_PATH"

cd $(dirname "$0")

EXEC_PATH=/tmp/minui_exec
NEXT_PATH="/tmp/next"
rm -f $LOGS_PATH/minui.txt
touch "$EXEC_PATH" && sync
FAILS=0
while [ -f "$EXEC_PATH" ]; do
	T0=$(date +%s)
	minui.elf >> $LOGS_PATH/minui.txt 2>&1
	RC=$?
	# crash guard: 3 quick failures in a row -> give up (boot script falls back to EmulationStation)
	if [ $RC -ne 0 ] && [ $(( $(date +%s) - T0 )) -lt 3 ]; then FAILS=$((FAILS+1)); else FAILS=0; fi
	if [ $FAILS -ge 3 ]; then echo "minui.elf failing (rc=$RC), leaving" >> $LOGS_PATH/minui.txt; rm -f "$EXEC_PATH"; break; fi
	echo `date +'%F %T'` > "$DATETIME_PATH"
	sync
	if [ -f $NEXT_PATH ]; then
		CMD=`cat $NEXT_PATH`
		rm -f $NEXT_PATH
		eval $CMD
		echo `date +'%F %T'` > "$DATETIME_PATH"
		sync
	fi
done
