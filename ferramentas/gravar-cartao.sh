#!/bin/bash
# Grava a imagem do MeuKPGX01 num cartão microSD e aumenta a partição de
# ROMs para ocupar o cartão inteiro.
#
# Uso (no PC, como root):
#   sudo ferramentas/gravar-cartao.sh <MeuKPGX01.img ou .img.xz> /dev/sdX
#
# ATENÇÃO: tudo o que estiver no cartão /dev/sdX será apagado.
set -euo pipefail

IMG=${1:-}; DEV=${2:-}
die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "rode com sudo"
[ -f "$IMG" ] || die "imagem não encontrada: $IMG"
[ -b "$DEV" ] || die "cartão não encontrado: $DEV (veja com: lsblk)"
[ "$(lsblk -dno TYPE "$DEV")" = disk ] || die "$DEV não é um disco inteiro (use /dev/sdX, não /dev/sdX1)"
for t in sfdisk blkid mount umount dd xz lsblk blockdev partx; do command -v $t >/dev/null || die "falta o programa $t"; done

# refuse anything that looks like a system disk
SIZE_GB=$(( $(blockdev --getsize64 "$DEV") / 1000000000 ))
[ "$SIZE_GB" -le 512 ] || die "$DEV tem ${SIZE_GB} GB; não parece um cartão microSD"
if lsblk -nro MOUNTPOINT "$DEV" | grep -qE '^/$|^/boot|^/home|^/var|^/usr|^/sysroot'; then
	die "$DEV tem partições do sistema do PC montadas"
fi

case "$IMG" in
	*.xz) IMG_BYTES=$(xz -l --robot "$IMG" | awk '$1=="totals"{print $5}') ;;
	*)    IMG_BYTES=$(stat -c %s "$IMG") ;;
esac
[ "$IMG_BYTES" -lt "$(blockdev --getsize64 "$DEV")" ] || die "a imagem ($((IMG_BYTES/1000000)) MB) não cabe no cartão (${SIZE_GB} GB)"
echo "Imagem: $((IMG_BYTES/1000000)) MB"

echo "Cartão escolhido:"
lsblk -o NAME,SIZE,MODEL,TRAN,MOUNTPOINT "$DEV"
echo
echo "TUDO o que estiver em $DEV (${SIZE_GB} GB) será APAGADO."
read -r -p "Para continuar, digite APAGAR: " ok
[ "$ok" = APAGAR ] || die "cancelado"

case "$DEV" in *[0-9]) PFX="${DEV}p" ;; *) PFX="$DEV" ;; esac

# grow the last partition (and its extended partition, on MBR) to the end
# of the disk; sets LAST to the number of that partition
grow_last_partition() {
	local d=$1 tab label ext
	tab=$(sfdisk -d "$d")
	label=$(echo "$tab" | awk '/^label:/{print $2}')
	# "number start type" for every partition
	parts=$(echo "$tab" | awk -F' : ' '/ : start=/{ match($1,/[0-9]+$/); n=substr($1,RSTART); match($2,/start= *[0-9]+/); st=substr($2,RSTART+6)+0; ty=""; if (match($2,/type=[^,]*/)) ty=substr($2,RSTART+5,RLENGTH-5); print n, st, ty }')
	LAST=$(echo "$parts" | awk '$3!="5" && $3!="f" && $3!="85"' | sort -k2 -n | tail -1 | cut -d' ' -f1)
	ext=$(echo "$parts" | awk '$3=="5" || $3=="f" || $3=="85" {print $1}' | head -1)
	[ "$label" = gpt ] && sfdisk -q --relocate gpt-bak-std "$d"
	[ -n "$ext" ] && echo ", +" | sfdisk --no-reread --no-tell-kernel -q -N "$ext" "$d"
	echo ", +" | sfdisk --no-reread --no-tell-kernel -q -N "$LAST" "$d"
}

# the desktop mounts the card's partitions again as soon as they appear
umount_all() { local p; for p in $(lsblk -lnpo NAME "$DEV" | tail -n +2); do umount "$p" 2>/dev/null || true; done; }
reread() { # makes the kernel see the new partition table
	local i
	for i in 1 2 3 4 5 6 7 8 9 10; do
		sync; umount_all
		blockdev --rereadpt "$DEV" 2>/dev/null && { sleep 2; return 0; }
		sleep 1
	done
	umount_all; partx -u "$DEV" 2>/dev/null && { sleep 2; return 0; }
	die "o PC não liberou o cartão; tire e coloque o cartão de novo e rode este comando outra vez"
}

echo "== 1/4 Desmontando o cartão"
umount_all

echo "== 2/4 Gravando a imagem"
case "$IMG" in
	*.xz) xz -dc "$IMG" | dd of="$DEV" bs=4M conv=fsync status=progress ;;
	*)    dd if="$IMG" of="$DEV" bs=4M conv=fsync status=progress ;;
esac
reread

echo "== 3/4 Aumentando a partição de ROMs"
grow_last_partition "$DEV"
reread
ROMS="${PFX}${LAST}"
echo "partição de ROMs: $(( $(blockdev --getsize64 "$ROMS") / 1000000 )) MB"

echo "== 4/4 Formatando as ROMs no tamanho novo e recolocando o MinUI"
FS=$(blkid -p -o value -s TYPE "$ROMS"); FSLABEL=$(blkid -p -o value -s LABEL "$ROMS" || true)
TMP=$(mktemp -d); mkdir "$TMP/m" "$TMP/files"
umount_all; mount "$ROMS" "$TMP/m"; cp -a "$TMP/m/." "$TMP/files/"; umount "$TMP/m"
umount_all
case "$FS" in
	exfat) mkfs.exfat ${FSLABEL:+-n "$FSLABEL"} "$ROMS" ;;
	ext4)  mkfs.ext4 -q -F ${FSLABEL:+-L "$FSLABEL"} "$ROMS" ;;
	*)     mkfs.vfat -F 32 ${FSLABEL:+-n "$FSLABEL"} "$ROMS" ;;
esac
mount "$ROMS" "$TMP/m"; cp -r "$TMP/files/." "$TMP/m/"; sync; umount "$TMP/m"
rm -rf "$TMP"

lsblk -o NAME,SIZE,FSTYPE,LABEL "$DEV"
echo "Pronto. Pode tirar o cartão e colocar no console."
echo "As ROMs vão nas pastas roms/gb, roms/gba, roms/snes etc. da partição grande."
