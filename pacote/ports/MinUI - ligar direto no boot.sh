#!/bin/bash
# Makes the console boot straight into MinUI (runs as root on the console).
# Undo: MinUI > Tools > "Desativar MinUI no boot".
LOG=/userdata/roms/minui/kpgx01-install.log
exec > "$LOG" 2>&1
echo "install $(date)"
CONF=/userdata/system/batocera.conf
[ -f /userdata/system/batocera.conf.bak-antes-minui ] || cp "$CONF" /userdata/system/batocera.conf.bak-antes-minui
[ -f /userdata/system/custom.sh ] && [ ! -f /userdata/system/custom.sh.bak-antes-minui ] && cp /userdata/system/custom.sh /userdata/system/custom.sh.bak-antes-minui
cp /userdata/roms/minui/kpgx01-custom.sh /userdata/system/custom.sh
chmod +x /userdata/system/custom.sh
batocera-settings-set system.es.atstartup 0
echo "es.atstartup = $(batocera-settings-get system.es.atstartup)"
sync
echo "ok"
