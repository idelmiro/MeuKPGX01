#!/bin/sh
# Next boot goes back to EmulationStation; then leaves MinUI.
LOG=/userdata/roms/minui/kpgx01-install.log
echo "uninstall $(date)" >> $LOG
rm -f /userdata/system/custom.sh
[ -f /userdata/system/custom.sh.bak-antes-minui ] && mv /userdata/system/custom.sh.bak-antes-minui /userdata/system/custom.sh
batocera-settings-set system.es.atstartup 1 >> $LOG 2>&1
sync
rm -f /tmp/minui_exec
