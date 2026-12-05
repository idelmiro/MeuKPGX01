#!/bin/sh
# Clean shutdown: stop the MinUI loop, flush the card and power off.
rm -f /tmp/minui_exec
sync
poweroff
