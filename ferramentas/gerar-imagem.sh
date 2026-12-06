#!/bin/bash
# Gera a imagem enxuta do MeuKPGX01 a partir do backup do cartão de fábrica.
#
# Uso (no PC, como root):
#   sudo ferramentas/gerar-imagem.sh [--publica] <backup-do-cartao.img> <pasta-cartao> [saida.img]
#
#   --publica       imagem para distribuir: sem as BIOS (ficam só as pastas
#                   vazias, com instruções) e sem dados deste console
#                   (histórico, logs, chaves, ID da máquina, swap)
#
#   <pasta-cartao>  arquivos do MeuKPGX01 (build/cartao do build.sh, ou o
#                   cartao.zip da página de versões do GitHub, descompactado)
#
# O backup NÃO é alterado (é aberto só para leitura). O resultado é uma
# imagem nova, com:
#   - as partições de boot e kernel de fábrica, iguais (só o logo muda)
#   - o sistema (squashfs) só com o que o MinUI usa
#   - as partições "rootfs" (/boot) e "SHARE" (/userdata) limpas e menores,
#     para sobrar mais cartão para as ROMs
#   - a partição de ROMs (1 GB na imagem; o gravar-cartao.sh a estica até o
#     fim do cartão) com o MinUI e as BIOS que o MinUI usa
#   - o console ligando direto no MinUI, com a tela de boot do MeuKPGX01
# No final gera também <saida>.xz (compactada) para guardar ou publicar.
# Precisa de uns 8 GB livres na pasta da saída (arquivos de trabalho).
set -euo pipefail

PUBLICA=0
[ "${1:-}" = --publica ] && { PUBLICA=1; shift; }
ORIG=${1:-}; CARTAO=${2:-}; OUT=${3:-MeuKPGX01-$(date +%Y%m%d).img}
ROMS_MB=1024       # ROMs partition in the image (grown when written to a card)
BOOTP_MB=128       # "rootfs" partition, mounted as /boot (uses ~6 MB)
SHARE_MIN_MB=512   # "SHARE" partition, /userdata (settings and the swap file)

die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "rode com sudo"
[ -f "$ORIG" ] || die "backup não encontrado: $ORIG"
[ -f "$CARTAO/minui/kpgx01-run.sh" ] || die "pasta do MeuKPGX01 inválida: $CARTAO"
[ -e "$OUT" ] && die "$OUT já existe"
for t in losetup sfdisk blkid mount umount dd truncate xz e2fsck resize2fs mkfs.vfat python3 \
         unsquashfs mksquashfs; do
	command -v $t >/dev/null || die "falta o programa $t"
done
CARTAO=$(realpath "$CARTAO")

# work files go next to the output (on disk: /tmp is often in RAM)
WORK=$(mktemp -d "$(dirname "$(realpath -m "$OUT")")/.meukpgx01-trabalho.XXXX")
cleanup() {
	set +e
	for m in "$WORK"/m*; do mountpoint -q "$m" && umount "$m"; done
	for f in "$ORIG" "$OUT" "$WORK"/*.ext4; do
		[ -e "$f" ] || continue
		for l in $(losetup -j "$f" | cut -d: -f1); do losetup -d "$l"; done
	done
	rm -rf "$WORK"
}
trap cleanup EXIT
mnt_ro() { mount -o ro "$1" "$2" 2>/dev/null || mount -o ro,noload "$1" "$2" 2>/dev/null; }
parts_of() { # sfdisk dump -> lines "number start size"
	python3 - "$1" <<'PY'
import re, sys
for line in open(sys.argv[1]):
    m = re.match(r'^\S*?(\d+) : start=\s*(\d+), size=\s*(\d+)', line)
    if m: print(m.group(1), m.group(2), m.group(3))
PY
}
# partdev <image> <table> <number> [ro]: loop device for one partition, by
# offset (works even where the kernel does not create /dev/loopXpN)
partdev() {
	local start size
	start=$(awk -v n="$3" '$1==n{print $2}' "$2"); size=$(awk -v n="$3" '$1==n{print $3}' "$2")
	losetup -f --show ${4:+-r} -o $((start*512)) --sizelimit $((size*512)) "$1"
}
# copy_part <number> <file>: one partition of the backup into a file
copy_part() {
	dd if="$ORIG" of="$2" bs=4M iflag=skip_bytes,count_bytes status=none \
	   skip=$(( $(start_of $1) * 512 )) count=$(( $(size_of $1) * 512 ))
}
fsck_ext4() { # exit codes 0-3 are fine (3 = fixed, but must reboot: not our case)
	local r=0; e2fsck -fy "$1" >/dev/null 2>&1 || r=$?
	[ $r -lt 4 ] || die "erro no e2fsck de $(basename "$1") (código $r)"
}
zero_free() { # fills free space with zeros, so the .xz gets smaller
	mkdir -p "$WORK/mz"; mount -o loop "$1" "$WORK/mz"
	dd if=/dev/zero of="$WORK/mz/zero.tmp" bs=4M status=none 2>/dev/null || true
	rm -f "$WORK/mz/zero.tmp"; umount "$WORK/mz"
}

echo "== 1/8 Lendo o backup (somente leitura)"
sfdisk -d "$ORIG" > "$WORK/tabela.txt"
[ "$(awk '/^label:/{print $2}' "$WORK/tabela.txt")" = gpt ] || die "tabela de partições não é GPT"
parts_of "$WORK/tabela.txt" > "$WORK/parts.txt"
cat "$WORK/parts.txt"
start_of() { awk -v n="$1" '$1==n{print $2}' "$WORK/parts.txt"; }
size_of()  { awk -v n="$1" '$1==n{print $3}' "$WORK/parts.txt"; }

# find the partitions by their content
ROOT=""; SHARE=""; ROMS=""; BOOTP=""; LOGOP=""
mkdir -p "$WORK/mp"
for n in $(cut -d' ' -f1 "$WORK/parts.txt"); do
	p=$(partdev "$ORIG" "$WORK/parts.txt" $n ro)
	if mnt_ro "$p" "$WORK/mp"; then
		[ -f "$WORK/mp/etc/init.d/S31emulationstation" ] && ROOT=$n
		[ -f "$WORK/mp/system/batocera.conf" ] && SHARE=$n
		[ -d "$WORK/mp/roms" ] && ROMS=$n
		[ -f "$WORK/mp/batocera-boot.conf" ] && BOOTP=$n
		[ -f "$WORK/mp/bootlogo.bmp" ] && LOGOP=$n
		umount "$WORK/mp"
	elif [ "$(blkid -p -o value -s TYPE "$p" || true)" = squashfs ] \
	     && unsquashfs -l "$p" 2>/dev/null | grep "/etc/init.d/S31emulationstation$" >/dev/null; then
		# no squashfs support in this kernel (grep without -q: pipefail)
		ROOT=$n
	fi
	losetup -d "$p"
done
echo "sistema = p$ROOT, boot = p$BOOTP, SHARE = p$SHARE, ROMs = p$ROMS, logo = p$LOGOP"
[ -n "$ROOT" ] && [ -n "$BOOTP" ] && [ -n "$SHARE" ] && [ -n "$ROMS" ] || die "não achei as partições do sistema"
# the last four partitions, in this order, are rebuilt; everything before stays as is
ORDER=$(sort -k2 -n "$WORK/parts.txt" | tail -4 | cut -d' ' -f1 | tr '\n' ' ')
[ "$ORDER" = "$ROOT $BOOTP $SHARE $ROMS " ] || die "ordem das partições inesperada: $ORDER"
p=$(partdev "$ORIG" "$WORK/parts.txt" $ROOT ro)
[ "$(blkid -p -o value -s TYPE "$p")" = squashfs ] || die "o sistema (p$ROOT) não é squashfs"
losetup -d "$p"
p=$(partdev "$ORIG" "$WORK/parts.txt" $ROMS ro)
ROMS_FS=$(blkid -p -o value -s TYPE "$p"); ROMS_LABEL=$(blkid -p -o value -s LABEL "$p" || true)
losetup -d "$p"

echo "== 2/8 Sistema: tirando o que o MinUI não usa"
copy_part $ROOT "$WORK/sistema-orig.sqfs"
INFO=$(unsquashfs -s "$WORK/sistema-orig.sqfs")
COMP=$(echo "$INFO" | awk '/^Compression /{print $2}')
BS=$(echo "$INFO" | awk '/^Block size /{print $3}')
echo "squashfs: compressão $COMP, bloco $BS"
unsquashfs -q -d "$WORK/sq" "$WORK/sistema-orig.sqfs" >/dev/null
rm -f "$WORK/sistema-orig.sqfs"
R="$WORK/sq"
before=$(du -sm "$R" | cut -f1)
KEEP="gambatte gpsp mgba fceumm snes9x2005_plus picodrive pcsx_rearmed mednafen_ngp fbneo"
for f in "$R"/usr/lib/libretro/*_libretro.so; do
	core=$(basename "$f" _libretro.so)
	echo " $KEEP " | grep -q " $core " || rm -f "$f"
done
# boot services MinUI does not need (the splash video alone cost ~8 s;
# S12overlays only prepared folders for RetroArch and EmulationStation)
for f in S01bootanimation S03system-splash S28splash S30splashscreencontrol S12overlays \
         S05avahi-setup.sh S50avahi-daemon S08connman S25lircd S29namebluetooth S31sixad \
         S32bluetooth S35iptables S49ntp S61cec S91smb S93wsdd S97joycond S99synctime; do
	rm -f "$R/etc/init.d/$f"
done
# EmulationStation; RetroArch itself (MinUI loads the cores directly) and its
# data; the stand-alone emulators and their data (MAME, PPSSPP, ScummVM,
# DraStic, Amiga, C64, N64, J2ME with Java...); Kodi/VLC; the boot video, menu
# music, cheats and shaders; the General MIDI soundfonts; translations and the
# Chinese/Japanese/Korean fonts. datainit/{roms,bios,music...} would be copied
# back to the card on every boot where they are missing.
D="$R/usr/share/batocera/datainit"
rm -rf "$R"/usr/share/emulationstation "$R"/usr/bin/emulationstation "$R"/usr/bin/emulationstation-standalone \
       "$R"/usr/bin/retroarch "$R"/usr/share/libretro \
       "$R"/usr/bin/mame-sa "$R"/usr/share/mame-sa "$R"/usr/lib/jvm \
       "$R"/usr/share/scummvm "$R"/usr/share/hypseus-singe "$R"/usr/share/ppsspp "$R"/usr/share/drastic \
       "$R"/usr/share/amiberry "$R"/usr/share/vice "$R"/usr/share/fs-uae "$R"/usr/share/simcoupe \
       "$R"/usr/share/mupen64plus "$R"/usr/lib/mupen64plus "$R"/usr/share/gam4980 \
       "$R"/usr/share/freej2me "$R"/usr/share/freej2me-plus "$R"/usr/share/od-commander \
       "$R"/usr/share/moonlight "$R"/usr/share/moonlight-embedded "$R"/usr/share/dmd-simulator \
       "$R"/usr/lib/vlc "$R"/usr/share/vlc "$R"/usr/lib/kodi "$R"/usr/share/kodi \
       "$R"/usr/share/batocera/music "$R"/usr/share/batocera/splash "$R"/usr/share/batocera/cheats \
       "$R"/usr/share/batocera/shaders \
       "$D"/roms "$D"/bios "$D"/music "$D"/splash "$D"/kodi "$D"/library "$D"/extractions "$D"/recordings \
       "$D"/system/.kodi \
       "$R"/usr/share/soundfonts "$R"/usr/share/espeak-data "$R"/usr/share/locale "$R"/usr/lib/locale/locale-archive \
       "$R"/usr/share/fonts/opentype/noto "$R"/usr/share/fonts/truetype/noto "$R"/usr/share/fonts/truetype/wqy
for f in scummvm fbneo fbneo-plus flycast amiberry PPSSPPSDL PPSSPP ppsspp_2021 ppsspp_xtreme hatari \
         sdlpal easyrpg-player x128 xscpu64 x64 x64sc xvic xpet xplus4 x64dtv xcbm5x0 xcbm2 \
         drastic hypseus-singe mupen64plus simcoupe fs-uae moonlight kodi kodi.bin vlc mpv; do
	rm -f "$R/usr/bin/$f"
done
if [ $PUBLICA = 1 ]; then
	# no copyrighted BIOS anywhere in the system
	find "$R" -type f \( -iname 'scph*.bin' -o -iname 'psxonpsp660.bin' -o -iname 'gba_bios.bin' \
	     -o -iname 'gb_bios.bin' -o -iname 'gbc_bios.bin' -o -iname 'neogeo.zip' \) -print -delete | sed "s#^$R#  BIOS removida: #"
	find "$R" -type f -iname '*bios*' ! -path '*/lib/modules/*' ! -name '*.ko' ! -name '*.so*' ! -name '*.py*' ! -name '*.h' \
	     | sed "s#^$R#  (conferir) #" | head -20
fi
after=$(du -sm "$R" | cut -f1)
echo "sistema: ${before} MB -> ${after} MB (descompactado)"
mksquashfs "$R" "$WORK/sistema.sqfs" -comp "$COMP" -b "$BS" -noappend -quiet >/dev/null
rm -rf "$R"
unsquashfs -s "$WORK/sistema.sqfs" >/dev/null || die "o sistema novo não abre"
SQ_BYTES=$(stat -c %s "$WORK/sistema.sqfs")
echo "sistema compactado: $(( SQ_BYTES / 1048576 )) MB (era $(( $(size_of $ROOT) / 2048 )) MB)"

echo "== 3/8 Partição de boot (rootfs) com a tela de boot, menor"
copy_part $BOOTP "$WORK/boot.ext4"
fsck_ext4 "$WORK/boot.ext4"
mkdir -p "$WORK/mb"; mount -o loop "$WORK/boot.ext4" "$WORK/mb"
if [ -f "$CARTAO/boot/boot-custom.sh" ]; then
	cp "$CARTAO/boot/boot-custom.sh" "$WORK/mb/boot-custom.sh"
	rm -rf "$WORK/mb/meukpgx01"; cp -r "$CARTAO/boot/meukpgx01" "$WORK/mb/"
fi
# public image: no random seed saved by this console
[ $PUBLICA = 1 ] && sed -i '/^randomseed=/d' "$WORK/mb/batocera-boot.conf"
used=$(df -m --output=used "$WORK/mb" | tail -1 | tr -d ' ')
umount "$WORK/mb"
[ $(( used * 2 + 32 )) -le $BOOTP_MB ] || BOOTP_MB=$(( used * 2 + 32 ))
fsck_ext4 "$WORK/boot.ext4"
resize2fs "$WORK/boot.ext4" ${BOOTP_MB}M >/dev/null 2>&1 || die "resize2fs da partição de boot falhou"
truncate -s ${BOOTP_MB}M "$WORK/boot.ext4"
fsck_ext4 "$WORK/boot.ext4"; zero_free "$WORK/boot.ext4"
echo "boot: usa ${used} MB, partição de ${BOOTP_MB} MB (era $(( $(size_of $BOOTP) / 2048 )) MB)"

echo "== 4/8 SHARE: tirando temas, cópia dos cores e BIOS (as do MinUI vão para as ROMs)"
copy_part $SHARE "$WORK/share.ext4"
fsck_ext4 "$WORK/share.ext4"
mkdir -p "$WORK/ms"; mount -o loop "$WORK/share.ext4" "$WORK/ms"
S="$WORK/ms"
# BIOS files the MinUI cores use go to Bios/<system> in the ROMs partition
mkdir -p "$WORK/bios"
bios_to() { # <system> <file>
	mkdir -p "$WORK/bios/$1"; [ -e "$WORK/bios/$1/$(basename "$2")" ] || cp "$2" "$WORK/bios/$1/"
}
if [ -d "$S/bios" ]; then
	while IFS= read -r -d '' f; do
		case "$(basename "$f" | tr 'A-Z' 'a-z')" in
			scph*.bin|psxonpsp660.bin|ps1_rom.bin) bios_to PS "$f" ;;
			gba_bios.bin) bios_to GBA "$f" ;;
			gb_bios.bin)  bios_to GB "$f" ;;
			gbc_bios.bin) bios_to GBC "$f" ;;
			neogeo.zip)   bios_to FBN "$f" ;;
		esac
	done < <(find "$S/bios" -maxdepth 2 -type f -print0)
fi
if [ $PUBLICA = 1 ]; then echo "imagem pública: as BIOS não entram"
else echo "BIOS levadas para as ROMs: $(cd "$WORK/bios" && find . -type f | sed 's#^\./##' | sort | tr '\n' ' ')"; fi
rm -rf "$S"/system-themes "$S"/cores "$S"/cores-info "$S"/bios "$S"/music "$S"/splash "$S"/kodi \
       "$S"/library "$S"/extractions "$S"/recordings "$S"/assets "$S"/shaders "$S"/cheats "$S"/overlays \
       "$S"/joypads "$S"/datebase "$S"/database "$S"/decorations "$S"/themes "$S"/.tmp \
       "$S"/system/.kodi "$S"/system/.cache "$S"/system/logs/*
sed -i '/^system\.es\.atstartup=/d' "$S/system/batocera.conf"
printf '\n# MeuKPGX01: MinUI no lugar da EmulationStation\nsystem.es.atstartup=0\n' >> "$S/system/batocera.conf"
cp "$CARTAO/minui/kpgx01-custom.sh" "$S/system/custom.sh"; chmod +x "$S/system/custom.sh"
if [ $PUBLICA = 1 ]; then
	# nothing that belongs to this console: machine ID (recreated at boot),
	# SSH/Bluetooth keys, game history, factory test log, Wi-Fi network, and
	# the swap file is rewritten with zeros (it can hold pieces of memory)
	rm -rf "$S"/system/machine-id "$S"/system/ssh "$S"/system/.ssh "$S"/system/bluetooth \
	       "$S"/system/configs/retroarch/content_history.lpl "$S"/system/configs/factory-test \
	       "$S"/system/.local/share/recently-used.xbel "$S"/system/.bash_history "$S"/system/.ash_history
	sed -i -e 's/^wifi\.ssid=.*/wifi.ssid=/' -e 's/^wifi\.key=.*/wifi.key=/' "$S/system/batocera.conf"
	while IFS= read -r -d '' sw; do
		sz=$(stat -c %s "$sw")
		dd if=/dev/zero of="$sw" bs=1M count=$((sz/1048576)) status=none
		command -v mkswap >/dev/null && mkswap "$sw" >/dev/null 2>&1
		echo "swap zerado: ${sw#$S/}"
	done < <(find "$S" -xdev -type f \( -name swapfile -o -name '*.swap' \) -print0)
fi
used=$(df -m --output=used "$S" | tail -1 | tr -d ' ')
{ du -sm "$S"/* "$S"/.[!.]* 2>/dev/null || true; } | sort -rn | head -5 | sed "s#$S/#  #"
umount "$S"
SHARE_MB=$(( used * 3 / 2 + 256 )); [ $SHARE_MB -ge $SHARE_MIN_MB ] || SHARE_MB=$SHARE_MIN_MB
fsck_ext4 "$WORK/share.ext4"
resize2fs "$WORK/share.ext4" ${SHARE_MB}M >/dev/null 2>&1 || die "resize2fs da SHARE falhou"
truncate -s ${SHARE_MB}M "$WORK/share.ext4"
fsck_ext4 "$WORK/share.ext4"; zero_free "$WORK/share.ext4"
echo "SHARE: usa ${used} MB, partição de ${SHARE_MB} MB (era $(( $(size_of $SHARE) / 2048 )) MB)"

echo "== 5/8 Nova tabela de partições"
P_ROOT=$(start_of $ROOT)
S_ROOT=$(( (SQ_BYTES / 512 + 65536 + 2047) / 2048 * 2048 ))   # +32 MiB, MiB multiple
P_BOOT=$((P_ROOT + S_ROOT));   S_BOOT=$((BOOTP_MB * 2048))
P_SHARE=$((P_BOOT + S_BOOT));  S_SHARE=$((SHARE_MB * 2048))
P_ROMS=$((P_SHARE + S_SHARE)); S_ROMS=$((ROMS_MB * 2048))
END=$((P_ROMS + S_ROMS))
python3 - "$WORK/tabela.txt" "$WORK/nova.txt" "$OUT" \
	"$ROOT:$P_ROOT:$S_ROOT" "$BOOTP:$P_BOOT:$S_BOOT" "$SHARE:$P_SHARE:$S_SHARE" "$ROMS:$P_ROMS:$S_ROMS" <<'PY'
import re, sys
src, dst, dev = sys.argv[1:4]
new = {a: (int(b), int(c)) for a, b, c in (x.split(':') for x in sys.argv[4:])}
out = []
for line in open(src):
    if line.startswith(('last-lba:', 'device:')):
        continue
    m = re.match(r'^\S*?(\d+) : start=\s*(\d+), size=\s*(\d+)(.*)$', line.rstrip('\n'))
    if m:
        n, start, size, rest = m.group(1), int(m.group(2)), int(m.group(3)), m.group(4)
        if n in new:
            start, size = new[n]
        line = f"{dev}{n} : start={start}, size={size}{rest}\n"
    out.append(line)
open(dst, 'w').writelines(out)
PY
truncate -s $(( (END + 2048) * 512 )) "$OUT"
# u-boot area and the boot partitions before the system: copied as they are
dd if="$ORIG" of="$OUT" bs=4M iflag=count_bytes count=$((P_ROOT * 512)) conv=notrunc,sparse status=none
sfdisk --no-reread --no-tell-kernel -q --wipe never --wipe-partitions never "$OUT" < "$WORK/nova.txt" 2>&1 | grep -v "GPT\|signature" || true
# safety: before the first partition only the partition table may change
TL=$(awk '/^table-length:/{print $2}' "$WORK/tabela.txt"); TL=${TL:-128}
GPT_END=$(( 2 + (TL * 128 + 511) / 512 ))
FIRST=$(sort -k2 -n "$WORK/parts.txt" | head -1 | cut -d' ' -f2)
if [ "$FIRST" -gt "$GPT_END" ]; then
	cmp -s -i $((GPT_END*512)):$((GPT_END*512)) -n $(( (FIRST-GPT_END)*512 )) "$ORIG" "$OUT" \
		|| die "a área antes da 1ª partição mudou além da tabela; parei por segurança"
fi
cmp -s -n $(( (P_ROOT - FIRST) * 512 )) -i $((FIRST*512)):$((FIRST*512)) "$ORIG" "$OUT" \
	|| die "as partições de boot não ficaram iguais às de fábrica"
sfdisk -d "$OUT" > "$WORK/tabela-nova.txt"
parts_of "$WORK/tabela-nova.txt" > "$WORK/parts-novo.txt"
[ "$(awk -v n=$ROMS '$1==n{print $2}' "$WORK/parts-novo.txt")" = "$P_ROMS" ] || die "a tabela nova não foi gravada"
sort -k2 -n "$WORK/parts-novo.txt" | awk '{printf "  p%s início %s, %d MB\n", $1, $2, $3/2048}'

echo "== 6/8 Gravando sistema, boot e SHARE nos novos lugares"
dd if="$WORK/sistema.sqfs" of="$OUT" bs=4M oflag=seek_bytes seek=$((P_ROOT*512))  conv=notrunc status=none
dd if="$WORK/boot.ext4"    of="$OUT" bs=4M oflag=seek_bytes seek=$((P_BOOT*512))  conv=notrunc status=none
dd if="$WORK/share.ext4"   of="$OUT" bs=4M oflag=seek_bytes seek=$((P_SHARE*512)) conv=notrunc status=none
rm -f "$WORK/sistema.sqfs" "$WORK/boot.ext4" "$WORK/share.ext4"
for n in $ROOT $BOOTP $SHARE; do
	p=$(partdev "$OUT" "$WORK/parts-novo.txt" $n ro)
	[ -n "$(blkid -p -o value -s TYPE "$p")" ] || die "a partição p$n não ficou legível"
	losetup -d "$p"
done
if [ -n "$LOGOP" ] && [ -f "$CARTAO/boot/bootlogo.bmp" ]; then
	p=$(partdev "$OUT" "$WORK/parts-novo.txt" $LOGOP)
	mkdir -p "$WORK/ml"; mount "$p" "$WORK/ml"
	cp "$CARTAO/boot/bootlogo.bmp" "$WORK/ml/bootlogo.bmp"; umount "$WORK/ml"; losetup -d "$p"
fi

echo "== 7/8 Partição de ROMs com o MinUI"
p=$(partdev "$OUT" "$WORK/parts-novo.txt" $ROMS)
case "$ROMS_FS" in
	exfat) command -v mkfs.exfat >/dev/null || die "falta mkfs.exfat (pacote exfatprogs)"
	       mkfs.exfat ${ROMS_LABEL:+-n "$ROMS_LABEL"} "$p" >/dev/null ;;
	ext4)  mkfs.ext4 -q ${ROMS_LABEL:+-L "$ROMS_LABEL"} "$p" ;;
	*)     mkfs.vfat -F 32 ${ROMS_LABEL:+-n "$ROMS_LABEL"} "$p" >/dev/null ;;
esac
mkdir -p "$WORK/mr"; mount "$p" "$WORK/mr"
mkdir -p "$WORK/mr/roms" "$WORK/mr/screenshots" "$WORK/mr/themes"
cp -r "$CARTAO/minui" "$WORK/mr/roms/"
rm -rf "$WORK/mr/roms/minui/Tools/kpgx01/Voltar ao EmulationStation.pak" \
       "$WORK/mr/roms/minui/Tools/kpgx01/Desativar MinUI no boot.pak"
mkdir -p "$WORK/mr/roms/minui/Bios"
if [ $PUBLICA = 1 ]; then
	# BIOS are copyrighted: only the folders, with what goes in each one
	B="$WORK/mr/roms/minui/Bios"
	mkdir -p "$B/PS" "$B/GBA" "$B/FBN/fbneo"
	printf 'Coloque aqui a BIOS do PlayStation (por exemplo scph5501.bin ou scph1001.bin).\nSem ela muitos jogos rodam, mas alguns não.\n' > "$B/PS/LEIA-ME.txt"
	printf 'Coloque aqui a BIOS do Game Boy Advance: gba_bios.bin (opcional).\n' > "$B/GBA/LEIA-ME.txt"
	printf 'Coloque aqui (e em fbneo/) a BIOS do Neo Geo: neogeo.zip.\nSem ela os jogos de Neo Geo não abrem.\n' > "$B/FBN/LEIA-ME.txt"
else
	cp -r "$WORK/bios/." "$WORK/mr/roms/minui/Bios/"
	# FBNeo looks for the Neo Geo BIOS in <system>/fbneo too
	[ -f "$WORK/bios/FBN/neogeo.zip" ] && { mkdir -p "$WORK/mr/roms/minui/Bios/FBN/fbneo"; cp "$WORK/bios/FBN/neogeo.zip" "$WORK/mr/roms/minui/Bios/FBN/fbneo/"; }
fi
for d in gb gbc gba nes snes megadrive psx mastersystem gamegear ngp ngpc neogeo fbneo; do
	mkdir -p "$WORK/mr/roms/$d"
done
cp "$CARTAO/../README.md" "$WORK/mr/LEIA-ME.md" 2>/dev/null || true
umount "$WORK/mr"; losetup -d "$p"

echo "== 8/8 Compactando"
for l in $(losetup -j "$OUT" | cut -d: -f1); do losetup -d "$l"; done
xz -T0 -k -6 "$OUT"
ls -lh "$OUT" "$OUT.xz"
echo
echo "Sistema antes das ROMs: $(( P_ROMS / 2048 )) MB (no cartão de fábrica: $(( $(start_of $ROMS) / 2048 )) MB)"
echo "Pronto. Grave no cartão com: sudo ferramentas/gravar-cartao.sh $OUT.xz /dev/sdX"
