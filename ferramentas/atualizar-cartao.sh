#!/bin/bash
# Atualiza um cartão que já tem o MeuKPGX01, sem apagar ROMs nem saves:
# copia o MinUI, a tela e os sons de boot e o custom.sh.
#
# Uso (no PC, como root):
#   sudo ferramentas/atualizar-cartao.sh <pasta-cartao> /dev/sdX
set -euo pipefail

CARTAO=${1:-}; DEV=${2:-}
die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "rode com sudo"
[ -f "$CARTAO/minui/kpgx01-run.sh" ] || die "pasta do MeuKPGX01 inválida: $CARTAO"
[ -b "$DEV" ] || die "cartão não encontrado: $DEV (veja com: lsblk)"
[ "$(lsblk -dno TYPE "$DEV")" = disk ] || die "$DEV não é um disco inteiro"
SIZE_GB=$(( $(blockdev --getsize64 "$DEV") / 1000000000 ))
[ "$SIZE_GB" -le 512 ] || die "$DEV tem ${SIZE_GB} GB; não parece um cartão microSD"

WORK=$(mktemp -d)
trap 'mountpoint -q "$WORK/m" && umount "$WORK/m"; rm -rf "$WORK"' EXIT
mkdir "$WORK/m"

# 1. unmount everything the desktop mounted (it may have mounted some parts
#    read-only), then check and fix every filesystem of the card: cards
#    pulled out or forced power-offs leave errors behind, and the console
#    then mounts the partition read-only
PARTS=$(lsblk -lnpo NAME "$DEV" | tail -n +2)
for p in $PARTS; do umount "$p" 2>/dev/null || true; done
sync
for p in $PARTS; do
	case "$(blkid -o value -s TYPE "$p" 2>/dev/null)" in
		ext4) echo "verificando $p (ext4)";  e2fsck -p "$p" || e2fsck -fy "$p" || true ;;
		vfat) echo "verificando $p (FAT)";   fsck.vfat -a "$p" || true ;;
	esac
done

# 2. copy the new files, partition by partition, found by their content
found=0
for p in $PARTS; do
	mount "$p" "$WORK/m" 2>/dev/null || continue
	M="$WORK/m"
	if [ -f "$M/bootlogo.bmp" ]; then
		cp "$CARTAO/boot/bootlogo.bmp" "$M/"; echo "logo de boot: $p"; found=$((found+1))
	fi
	if [ -f "$M/batocera-boot.conf" ]; then
		cp "$CARTAO/boot/boot-custom.sh" "$M/"
		rm -rf "$M/meukpgx01"; cp -r "$CARTAO/boot/meukpgx01" "$M/"
		echo "tela de boot: $p"; found=$((found+1))
	fi
	if [ -f "$M/system/batocera.conf" ]; then
		cp "$CARTAO/minui/kpgx01-custom.sh" "$M/system/custom.sh"; chmod +x "$M/system/custom.sh"
		echo "custom.sh: $p"; found=$((found+1))
	fi
	if [ -d "$M/roms/minui" ]; then
		# programs and scripts only: Roms, Saves, Bios and .userdata are kept;
		# the EmulationStation tools stay out if the card did not have them
		T="$M/roms/minui/Tools/kpgx01"
		had_es=0; [ -d "$T/Voltar ao EmulationStation.pak" ] && had_es=1
		cp -r "$CARTAO/minui/.system" "$CARTAO/minui/Emus" "$CARTAO/minui/Tools" "$M/roms/minui/"
		cp "$CARTAO"/minui/*.sh "$M/roms/minui/"
		[ $had_es = 1 ] || rm -rf "$T/Voltar ao EmulationStation.pak" "$T/Desativar MinUI no boot.pak"
		echo "MinUI: $p"; found=$((found+1))
	fi
	sync; umount "$M"
done
[ "$found" -ge 4 ] || echo "AVISO: só $found de 4 partes encontradas; este cartão tem o MeuKPGX01?"
echo "Pronto. Pode tirar o cartão."
