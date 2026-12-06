#!/bin/bash
# Gera a imagem enxuta do MeuKPGX01 a partir do backup do cartão de fábrica.
#
# Uso (no PC, como root):
#   sudo ferramentas/gerar-imagem.sh <backup-do-cartao.img> <pasta-cartao> [saida.img]
#
#   <pasta-cartao>  arquivos do MeuKPGX01 (build/cartao do build.sh, ou o
#                   cartao.zip da página de versões do GitHub, descompactado)
#
# O backup NÃO é alterado (é aberto só para leitura). O resultado é uma
# imagem nova, com:
#   - as partições do sistema de fábrica (boot, kernel, sistema, SHARE)
#   - o sistema sem EmulationStation e sem os emuladores não usados
#   - partição de ROMs pequena (1 GB), com o MinUI já instalado
#   - o console ligando direto no MinUI
# No final gera também <saida>.xz (compactada) para guardar ou publicar.
set -euo pipefail

ORIG=${1:-}; CARTAO=${2:-}; OUT=${3:-MeuKPGX01-$(date +%Y%m%d).img}
ROMS_MB=1024

die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "rode com sudo"
[ -f "$ORIG" ] || die "backup não encontrado: $ORIG"
[ -f "$CARTAO/minui/kpgx01-run.sh" ] || die "pasta do MeuKPGX01 inválida: $CARTAO"
[ -e "$OUT" ] && die "$OUT já existe"
for t in losetup sfdisk blkid mount umount dd truncate xz e2fsck mkfs.vfat blockdev python3; do
	command -v $t >/dev/null || die "falta o programa $t"
done

WORK=$(mktemp -d /tmp/meukpgx01.XXXX)
LOOPS=""
cleanup() {
	set +e
	for m in "$WORK"/m*; do mountpoint -q "$m" && umount "$m"; done
	# partdev runs in $(...) subshells, so find the loops by their file
	for l in $(losetup -j "$ORIG" | cut -d: -f1) $( [ -e "$OUT" ] && losetup -j "$OUT" | cut -d: -f1); do
		losetup -d "$l" 2>/dev/null
	done
	rm -rf "$WORK"
}
# partdev <image> <number> [ro]: loop device for one partition (by offset,
# works even where the kernel does not create /dev/loopXpN)
partdev() {
	local line start size l
	line=$(awk -v n="$2" '$1==n' "$WORK/parts.txt")
	start=$(echo "$line" | cut -d' ' -f2); size=$(echo "$line" | cut -d' ' -f3)
	l=$(losetup -f --show ${3:+-r} -o $((start*512)) --sizelimit $((size*512)) "$1")
	LOOPS="$LOOPS $l"; echo "$l"
}
trap cleanup EXIT

echo "== 1/7 Lendo o backup (somente leitura)"
sfdisk -d "$ORIG" > "$WORK/tabela.txt"
cat "$WORK/tabela.txt"
LABEL=$(awk '/^label:/{print $2}' "$WORK/tabela.txt")
# partition lines as "number start size"
python3 - "$WORK/tabela.txt" > "$WORK/parts.txt" <<'PY'
import re, sys
for line in open(sys.argv[1]):
    m = re.match(r'^\S*?(\d+) : start=\s*(\d+), size=\s*(\d+)', line)
    if m: print(m.group(1), m.group(2), m.group(3))
PY
cat "$WORK/parts.txt"
mnt_ro() { mount -o ro "$1" "$2" 2>/dev/null || mount -o ro,noload "$1" "$2" 2>/dev/null; }

# find the partitions by their content
ROOT=""; SHARE=""; ROMS=""; BOOTP=""; LOGOP=""
for n in $(cut -d' ' -f1 "$WORK/parts.txt"); do
	p=$(partdev "$ORIG" $n ro)
	mkdir -p "$WORK/mp"
	if ! mnt_ro "$p" "$WORK/mp"; then
		# no squashfs support in this kernel: look inside with unsquashfs
		# (grep without -q, so unsquashfs is not cut off under pipefail)
		if [ "$(blkid -o value -s TYPE "$p")" = squashfs ] && command -v unsquashfs >/dev/null \
		   && unsquashfs -l "$p" 2>/dev/null | grep "/etc/init.d/S31emulationstation$" >/dev/null; then
			ROOT=$n
		fi
		continue
	fi
	[ -f "$WORK/mp/etc/init.d/S31emulationstation" ] && ROOT=$n
	[ -f "$WORK/mp/system/batocera.conf" ] && SHARE=$n
	[ -d "$WORK/mp/roms" ] && ROMS=$n
	[ -f "$WORK/mp/batocera-boot.conf" ] && BOOTP=$n
	[ -f "$WORK/mp/bootlogo.bmp" ] && LOGOP=$n
	umount "$WORK/mp"
done
echo "sistema = p$ROOT, SHARE = p$SHARE, ROMs = p$ROMS, boot = p$BOOTP, logo = p$LOGOP, tabela $LABEL"
[ -n "$ROOT" ] && [ -n "$SHARE" ] && [ -n "$ROMS" ] || die "não achei as partições do sistema"
LAST=$(sort -k2 -n "$WORK/parts.txt" | tail -1 | cut -d' ' -f1)
[ "$ROMS" = "$LAST" ] || die "a partição de ROMs (p$ROMS) não é a última (p$LAST)"
ROMS_FS=$(blkid -o value -s TYPE "$(partdev "$ORIG" $ROMS ro)")
ROMS_LABEL=$(blkid -o value -s LABEL "$(partdev "$ORIG" $ROMS ro)" || true)
ROMS_START=$(awk -v n="$ROMS" '$1==n{print $2}' "$WORK/parts.txt")
ROMS_SECT=$((ROMS_MB*2048))
END=$((ROMS_START + ROMS_SECT))
echo "ROMs: $ROMS_FS, início no setor $ROMS_START"

echo "== 2/7 Copiando as partições do sistema"
truncate -s $(( (END + 2048) * 512 )) "$OUT"
dd if="$ORIG" of="$OUT" bs=1M count=$(( (ROMS_START + 2047) / 2048 )) conv=notrunc,sparse status=progress

echo "== 3/7 Ajustando a tabela de partições"
# shrink the ROMs partition (and the extended partition that holds it, on MBR)
python3 - "$WORK/tabela.txt" "$WORK/nova.txt" "$ROMS" "$ROMS_SECT" "$END" "$OUT" <<'PY'
import re, sys
src, dst, roms, size, end, dev = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]), int(sys.argv[5]), sys.argv[6]
out = []
for line in open(src):
    if line.startswith(('last-lba:', 'device:')):
        continue
    m = re.match(r'^\S*?(\d+) : start=\s*(\d+), size=\s*(\d+)(.*)$', line.rstrip('\n'))
    if m:
        n, start, rest = m.group(1), int(m.group(2)), m.group(4)
        if n == roms:
            size_n = size
        elif re.search(r'type=(5|f|85)\b', rest):  # extended partition (MBR)
            size_n = end - start
        else:
            size_n = int(m.group(3))
        line = f"{dev}{n} : start={start}, size={size_n}{rest}\n"
    out.append(line)
open(dst, 'w').writelines(out)
PY
cat "$WORK/nova.txt"
sfdisk --no-reread --no-tell-kernel "$OUT" < "$WORK/nova.txt"
# safety: only the partition table may change before the first partition
FIRST=$(sort -k2 -n "$WORK/parts.txt" | head -1 | cut -d' ' -f2)
if [ "$FIRST" -gt 34 ]; then
	cmp -s -i $((34*512)):$((34*512)) -n $(( (FIRST-34)*512 )) "$ORIG" "$OUT" \
		|| die "a área antes da 1ª partição mudou além da tabela; parei por segurança"
fi
sfdisk -d "$OUT" > "$WORK/tabela-nova.txt"
python3 - "$WORK/tabela-nova.txt" > "$WORK/parts.txt" <<'PY'
import re, sys
for line in open(sys.argv[1]):
    m = re.match(r'^\S*?(\d+) : start=\s*(\d+), size=\s*(\d+)', line)
    if m: print(m.group(1), m.group(2), m.group(3))
PY

echo "== 4/7 Criando a partição de ROMs com o MinUI"
NEWROMS=$(partdev "$OUT" $ROMS)
case "$ROMS_FS" in
	exfat) command -v mkfs.exfat >/dev/null || die "falta mkfs.exfat (pacote exfatprogs)"
	       mkfs.exfat ${ROMS_LABEL:+-n "$ROMS_LABEL"} "$NEWROMS" ;;
	ext4)  mkfs.ext4 -q ${ROMS_LABEL:+-L "$ROMS_LABEL"} "$NEWROMS" ;;
	*)     mkfs.vfat -F 32 ${ROMS_LABEL:+-n "$ROMS_LABEL"} "$NEWROMS" ;;
esac
mkdir -p "$WORK/mroms"; mount "$NEWROMS" "$WORK/mroms"
mkdir -p "$WORK/mroms/roms" "$WORK/mroms/screenshots" "$WORK/mroms/themes"
cp -r "$CARTAO/minui" "$WORK/mroms/roms/"
for d in gb gbc gba nes snes megadrive psx mastersystem gamegear ngp ngpc fbneo; do
	mkdir -p "$WORK/mroms/roms/$d"
done
cp "$CARTAO/../README.md" "$WORK/mroms/LEIA-ME.md" 2>/dev/null || true
umount "$WORK/mroms"

echo "== 5/7 Enxugando o sistema"
ROOTDEV=$(partdev "$OUT" $ROOT)
ROOTFS=$(blkid -o value -s TYPE "$ROOTDEV")
SLIM=1
slim_tree() { # $1 = root of the system tree
	local R=$1 f core
	local KEEP="gambatte gpsp mgba fceumm snes9x2005_plus picodrive pcsx_rearmed mednafen_ngp fbneo"
	for f in "$R"/usr/lib/libretro/*_libretro.so; do
		core=$(basename "$f" _libretro.so)
		echo " $KEEP " | grep -q " $core " || rm -f "$f"
	done
	rm -rf "$R"/usr/share/emulationstation "$R"/usr/bin/emulationstation "$R"/usr/bin/emulationstation-standalone
	# boot services MinUI does not need (splash video alone costs ~8 s)
	for f in S01bootanimation S03system-splash S28splash S30splashscreencontrol \
	         S05avahi-setup.sh S50avahi-daemon S08connman S25lircd S29namebluetooth S31sixad \
	         S32bluetooth S35iptables S49ntp S61cec S91smb S93wsdd S97joycond S99synctime; do
		rm -f "$R/etc/init.d/$f"
	done
	for f in scummvm fbneo fbneo-plus flycast amiberry PPSSPPSDL PPSSPP ppsspp_2021 ppsspp_xtreme hatari \
	         sdlpal easyrpg-player x128 xscpu64 x64 x64sc xvic xpet xplus4 x64dtv xcbm5x0 xcbm2; do
		rm -f "$R/usr/bin/$f"
	done
}
if [ "$ROOTFS" = squashfs ]; then
	# read-only compressed system: unpack, slim, repack with the same settings
	if ! command -v unsquashfs >/dev/null || ! command -v mksquashfs >/dev/null; then
		echo "AVISO: falta o squashfs-tools; o sistema fica como o de fábrica (com EmulationStation)"
		SLIM=0
	else
		INFO=$(unsquashfs -s "$ROOTDEV")
		COMP=$(echo "$INFO" | awk '/^Compression /{print $2}')
		BS=$(echo "$INFO" | awk '/^Block size /{print $3}')
		echo "squashfs: compressão $COMP, bloco $BS"
		unsquashfs -q -d "$WORK/sq" "$ROOTDEV"
		before=$(du -sm "$WORK/sq" | cut -f1)
		slim_tree "$WORK/sq"
		after=$(du -sm "$WORK/sq" | cut -f1)
		echo "sistema: ${before} MB -> ${after} MB (descompactado)"
		mksquashfs "$WORK/sq" "$WORK/sistema.sqfs" -comp "$COMP" -b "$BS" -noappend -quiet
		[ "$(stat -c %s "$WORK/sistema.sqfs")" -le "$(blockdev --getsize64 "$ROOTDEV")" ] || die "sistema novo não cabe na partição"
		dd if=/dev/zero of="$ROOTDEV" bs=4M status=none 2>/dev/null || true
		dd if="$WORK/sistema.sqfs" of="$ROOTDEV" bs=4M conv=notrunc,fsync status=none
		rm -rf "$WORK/sq" "$WORK/sistema.sqfs"
		unsquashfs -s "$ROOTDEV" >/dev/null || die "o sistema novo não abre"
	fi
else
	mkdir -p "$WORK/mroot"; mount "$ROOTDEV" "$WORK/mroot"
	before=$(df -m --output=used "$WORK/mroot" | tail -1)
	slim_tree "$WORK/mroot"
	after=$(df -m --output=used "$WORK/mroot" | tail -1)
	echo "sistema: ${before} MB -> ${after} MB"
	dd if=/dev/zero of="$WORK/mroot/zero.tmp" bs=4M status=none 2>/dev/null || true; rm -f "$WORK/mroot/zero.tmp"
	umount "$WORK/mroot"
	e2fsck -f -p "$ROOTDEV" || true
fi

if [ "$SLIM" = 1 ]; then
	mkdir -p "$WORK/mroms"; mount "$NEWROMS" "$WORK/mroms"
	rm -rf "$WORK/mroms/roms/minui/Tools/kpgx01/Voltar ao EmulationStation.pak" \
	       "$WORK/mroms/roms/minui/Tools/kpgx01/Desativar MinUI no boot.pak"
	umount "$WORK/mroms"
fi

echo "== 6/7 Configurando o boot direto no MinUI"
mkdir -p "$WORK/mshare"; mount "$(partdev "$OUT" $SHARE)" "$WORK/mshare"
S="$WORK/mshare/system"
sed -i '/^system\.es\.atstartup=/d' "$S/batocera.conf"
printf '\n# MeuKPGX01: MinUI no lugar da EmulationStation\nsystem.es.atstartup=0\n' >> "$S/batocera.conf"
cp "$CARTAO/minui/kpgx01-custom.sh" "$S/custom.sh"; chmod +x "$S/custom.sh"
rm -rf "$S"/logs/* "$S"/.cache
dd if=/dev/zero of="$WORK/mshare/zero.tmp" bs=4M status=none 2>/dev/null || true; rm -f "$WORK/mshare/zero.tmp"
umount "$WORK/mshare"

echo "== 6b Tela de boot do MeuKPGX01"
if [ -n "$LOGOP" ] && [ -f "$CARTAO/boot/bootlogo.bmp" ]; then
	mkdir -p "$WORK/mlogo"; mount "$(partdev "$OUT" $LOGOP)" "$WORK/mlogo"
	cp "$CARTAO/boot/bootlogo.bmp" "$WORK/mlogo/bootlogo.bmp"; umount "$WORK/mlogo"
fi
if [ -n "$BOOTP" ] && [ -f "$CARTAO/boot/boot-custom.sh" ]; then
	mkdir -p "$WORK/mboot"; mount "$(partdev "$OUT" $BOOTP)" "$WORK/mboot"
	cp "$CARTAO/boot/boot-custom.sh" "$WORK/mboot/boot-custom.sh"
	rm -rf "$WORK/mboot/meukpgx01"; cp -r "$CARTAO/boot/meukpgx01" "$WORK/mboot/"
	umount "$WORK/mboot"
fi

echo "== 7/7 Compactando"
for l in $(losetup -j "$OUT" | cut -d: -f1) $(losetup -j "$ORIG" | cut -d: -f1); do losetup -d "$l" 2>/dev/null; done
xz -T0 -k -6 "$OUT"
ls -lh "$OUT" "$OUT.xz"
echo "Pronto. Grave no cartão com: sudo ferramentas/gravar-cartao.sh $OUT.xz /dev/sdX"
