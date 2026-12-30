#!/bin/bash
# Mounts /mnt/sdcard (MinUI) over roms/minui, links the stock rom folders
# and runs the MinUI loop. Used by the Ports launcher and by the boot script.
BASE=/userdata/roms/minui
SD=/mnt/sdcard
ismounted() { awk -v d="$1" '{gsub(/\\040/," ",$2)} $2==d{f=1} END{exit !f}' /proc/mounts; }

mkdir -p "$SD"
ismounted "$SD" || mount --bind "$BASE" "$SD"
bindrom() { # $1 stock folder  $2 MinUI folder
	src="/userdata/roms/$1"; dst="$SD/Roms/$2"
	[ -d "$src" ] || return
	mkdir -p "$dst"
	ismounted "$dst" || mount --bind "$src" "$dst"
}
bindrom gb        "Game Boy (GB)"
bindrom gbc       "Game Boy Color (GBC)"
bindrom gba       "Game Boy Advance (GBA)"
bindrom nes       "Nintendo Entertainment System (FC)"
bindrom snes      "Super Nintendo Entertainment System (SFC)"
bindrom megadrive "Sega Genesis (MD)"
bindrom psx       "Sony PlayStation (PS)"
bindrom mastersystem "Sega Master System (SMS)"
bindrom gamegear  "Sega Game Gear (GG)"
bindrom ngp       "Neo Geo Pocket (NGP)"
bindrom ngpc      "Neo Geo Pocket Color (NGPC)"
bindrom neogeo    "Neo Geo (FBN)"
bindrom fbneo     "Arcade (FBN)"

# MinUI handles the Power button itself (tap = sleep, hold = power off).
# The stock retro-powerkey would suspend the whole system at the same time.
/etc/init.d/S50powerkey stop >/dev/null 2>&1
# MinUI also handles Vol+/- and Select+Vol (volume/brightness bar on screen)
/etc/init.d/S50hotkeys stop >/dev/null 2>&1

chmod +x "$SD"/.system/kpgx01/bin/* "$SD"/.system/kpgx01/paks/MinUI.pak/*.sh 2>/dev/null
# power LED off, if chosen in Tools > "LED de energia"
[ -f "$SD/kpgx01-led.sh" ] && bash "$SD/kpgx01-led.sh" aplicar
"$SD/.system/kpgx01/paks/MinUI.pak/launch.sh"

/etc/init.d/S50powerkey start >/dev/null 2>&1
/etc/init.d/S50hotkeys start >/dev/null 2>&1

for d in "$SD"/Roms/*; do ismounted "$d" && umount "$d"; done
umount "$SD"
