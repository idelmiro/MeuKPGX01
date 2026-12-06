#!/bin/bash
# Builds MeuKPGX01 (MinUI for the KNUP KP-GX01) and assembles the card files.
# Needs: arm-linux-gnueabihf-gcc (Ubuntu: apt install gcc-arm-linux-gnueabihf), git, make.
# VERSAO=v1.0 ./build.sh sets the version shown in MinUI (default: the date).
# Output: build/cartao/  -> copy its contents to the "roms" folder of the card.
set -e
cd "$(dirname "$0")"
ROOT=$PWD
export CROSS_COMPILE=arm-linux-gnueabihf-
export PREFIX=$ROOT/sysroot
export PLATFORM=kpgx01
export MYARCH="-marm -march=armv7-a -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard"

git rev-parse --short HEAD > src/hash.txt 2>/dev/null || echo dev > src/hash.txt
[ -d src/all/minarch/libretro-common ] || git clone --depth 1 https://github.com/libretro/libretro-common src/all/minarch/libretro-common

(cd src/kpgx01/libmsettings && make)
for d in minui minarch minput clock; do (cd src/all/$d && make); done

OUT=$ROOT/build/cartao
rm -rf "$OUT"; mkdir -p build; cp -a pacote "$OUT"
S=$OUT/minui/.system/kpgx01
cp src/all/minui/build/kpgx01/minui.elf src/all/minarch/build/kpgx01/minarch.elf "$S/bin/"
mkdir -p "$S/lib"; cp src/kpgx01/libmsettings/libmsettings.so "$S/lib/"
cp src/all/minput/build/kpgx01/minput.elf "$OUT/minui/Tools/kpgx01/Input.pak/"
cp src/all/clock/build/kpgx01/clock.elf "$OUT/minui/Tools/kpgx01/Clock.pak/"
# version screen (FN in the main menu) reads this file: name + commit
printf "MeuKPGX01 %s\n%s\n" "${VERSAO:-$(date +%Y.%m.%d)}" "$(cat src/hash.txt)" > "$OUT/minui/.system/version.txt"
echo "Pronto: $OUT"
