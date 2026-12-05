#!/bin/bash
# Opens MinUI from the stock Ports menu (EmulationStation keeps running behind).
exec > /userdata/roms/minui/kpgx01-launcher.log 2>&1
echo "ports start $(date)"
bash /userdata/roms/minui/kpgx01-run.sh
echo "ports end $(date)"
