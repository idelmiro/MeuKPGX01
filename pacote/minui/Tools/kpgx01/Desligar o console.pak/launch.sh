#!/bin/sh
# Clean shutdown: stop the MinUI loop, show "Desligando..." on both
# framebuffer pages, flush the card and power off.
rm -f /tmp/minui_exec
touch /tmp/kpgx01-poweroff
OFF="$SDCARD_PATH/.system/res/desligando.argb"
grep -q "^en" "$SHARED_USERDATA_PATH/language" 2>/dev/null && OFF="$SDCARD_PATH/.system/res/desligando-en.argb"
[ -f "$OFF" ] && cat "$OFF" "$OFF" > /dev/fb0 2>/dev/null
sync
poweroff
