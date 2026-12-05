#!/bin/sh
# KP-GX01: runs a rom with minarch using the stock libretro cores
# $1 rom  $2 slot  $3 state file  $4 alt  $5 RUN  $6 RUN2  $7 pak dir  $8 core
EMU_TAG=$(basename "${7}" .pak)
EMU_EXE=${8}
ROM="${1}"
mkdir -p "$BIOS_PATH/$EMU_TAG" "$SAVES_PATH/$EMU_TAG" "$CHEATS_PATH/$EMU_TAG"
HOME="$USERDATA_PATH"
cd "$HOME"
nice -n -20 minarch.elf "$CORES_PATH/${EMU_EXE}_libretro.so" "$ROM" $2 > "$LOGS_PATH/$EMU_TAG.txt" 2>&1
