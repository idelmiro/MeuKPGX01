#!/bin/sh
# Switches the interface between Portuguese (default) and English.
# MinUI reads SHARED_USERDATA_PATH/language when it starts again, right
# after this tool returns.
F="${SHARED_USERDATA_PATH:-/mnt/sdcard/.userdata/shared}/language"
mkdir -p "$(dirname "$F")"
if grep -q "^en" "$F" 2>/dev/null; then
	echo pt > "$F"
else
	echo en > "$F"
fi
sync
