#!/bin/bash
# Mede o que ocupa espaço numa imagem do MeuKPGX01 (ou no backup de fábrica)
# e grava o relatório em relatorio-sistema.txt, na pasta atual.
#
# Uso (no PC, como root):
#   sudo ferramentas/medir-sistema.sh MeuKPGX01-AAAAMMDD.img
set -euo pipefail
IMG=${1:-}
die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "rode com sudo"
[ -f "$IMG" ] || die "imagem não encontrada: $IMG"
command -v unsquashfs >/dev/null || die "falta o squashfs-tools"
OUT=$PWD/relatorio-sistema.txt
WORK=$(mktemp -d /tmp/medir.XXXX)
LOOPS=""
cleanup() { set +e; for m in "$WORK"/m*; do mountpoint -q "$m" && umount "$m"; done
	for l in $(losetup -j "$IMG" | cut -d: -f1); do losetup -d "$l"; done; rm -rf "$WORK"; }
trap cleanup EXIT

exec > >(tee "$OUT") 2>&1
echo "Imagem: $IMG"
sfdisk -d "$IMG" | grep -E "start=" | sed -E 's/.*img([0-9]+) : start= *([0-9]+), size= *([0-9]+).*name="([^"]*)".*/p\1 \4 \2 \3/' > "$WORK/parts.txt"
while read -r n name start size; do
	l=$(losetup -r -f --show -o $((start*512)) --sizelimit $((size*512)) "$IMG")
	fs=$(blkid -o value -s TYPE "$l" || true)
	echo
	echo "===== $n $name: $((size/2048)) MB, $fs"
	case "$fs" in
		squashfs)
			echo "compactado: $(unsquashfs -s "$l" | awk '/Filesystem size/{print $3, $4}')"
			unsquashfs -q -d "$WORK/sq" "$l" >/dev/null
			echo "--- descompactado: $(du -sh "$WORK/sq" | cut -f1)"
			echo "--- pastas maiores (nível 3)"
			du -m --max-depth=3 "$WORK/sq" | sort -rn | head -60 | sed "s#$WORK/sq##"
			echo "--- arquivos maiores"
			find "$WORK/sq" -type f -size +3M -printf '%s %p\n' | sort -rn | head -50 \
				| awk -v w="$WORK/sq" '{sub(w,"",$2); printf "%6d MB %s\n", $1/1048576, $2}'
			rm -rf "$WORK/sq"
			;;
		ext4|vfat)
			mkdir -p "$WORK/m"
			mount -o ro "$l" "$WORK/m" 2>/dev/null || mount -o ro,noload "$l" "$WORK/m"
			df -m "$WORK/m" | tail -1 | awk '{print "usado " $3 " MB de " $2 " MB"}'
			du -m --max-depth=2 "$WORK/m" 2>/dev/null | sort -rn | head -25 | sed "s#$WORK/m##"
			umount "$WORK/m"
			;;
	esac
done < "$WORK/parts.txt"
echo
echo "Relatório gravado em $OUT"
