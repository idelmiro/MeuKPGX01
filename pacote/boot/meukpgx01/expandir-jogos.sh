#!/bin/bash
# MeuKPGX01: makes the games partition (the last one, FAT32) use the whole
# card. Run by boot-custom.sh on every boot, before the partition is mounted;
# it only does something when the card has unused space after the partition
# (the image was written with balenaEtcher or similar) or when the
# partition is bigger than its file system.
#
#   1. partition: grows it until the end of the card (same start, type, name
#      and ID). The kernel learns the new size with partx or, if there is no
#      partx, with a restart.
#   2. file system: FAT32 cannot be grown, so the files (just MinUI on a new
#      card) are kept in memory, the partition is formatted again with the
#      new size and the files go back.
#
# Usage: expandir-jogos.sh [disk] [number]   (default: mmcblk0 7)
# Log: /tmp/kpgx01-expandir.log
DISK=${1:-mmcblk0}; N=${2:-7}
DEV=${EXP_DEV:-/dev/$DISK}
case "$DISK" in *[0-9]) PART=${DEV}p$N; PNAME=${DISK}p$N ;; *) PART=$DEV$N; PNAME=$DISK$N ;; esac
PART=${EXP_PART:-$PART}
SYS=${EXP_SYS:-/sys/class/block/$DISK}   # EXP_*: only for testing on a PC
LOG=/tmp/kpgx01-expandir.log
MIN_FREE=131072   # 64 MiB, in 512-byte sectors: less than that is left alone
log() { echo "$(cut -d' ' -f1 /proc/uptime) $*" >> $LOG; }

[ -e "$DEV" ] && [ -e "$PART" ] && [ -r "$SYS/$PNAME/start" ] || exit 0
start=$(cat $SYS/$PNAME/start); size=$(cat $SYS/$PNAME/size); disk=$(cat $SYS/size)
# it must be the last partition of the card
for f in $SYS/${DISK}*/start; do
	[ "$(cat $f)" -gt "$start" ] && exit 0
done
# and a FAT32 file system
[ "$(dd if=$PART bs=1 skip=82 count=5 2>/dev/null)" = FAT32 ] || exit 0

# --- 1. partition ---------------------------------------------------------
# (the backup GPT takes the last 33 sectors of the card)
if [ $((disk - start - size)) -gt $MIN_FREE ]; then
	log "partição $N: início $start, $size setores; cartão com $disk setores: aumentando"
	ok=0
	if command -v sgdisk >/dev/null; then
		info=$(sgdisk -i $N $DEV 2>/dev/null)
		type=$(echo "$info" | sed -n 's/^Partition GUID code: \([0-9A-Fa-f-]*\).*/\1/p')
		guid=$(echo "$info" | sed -n 's/^Partition unique GUID: \([0-9A-Fa-f-]*\).*/\1/p')
		name=$(echo "$info" | sed -n "s/^Partition name: '\(.*\)'.*/\1/p")
		# -e: backup GPT to the end of the card; -a 1: keep the same start
		# sector (it is not on a 1 MiB boundary)
		if [ -n "$type" ] && [ -n "$guid" ] && \
		   sgdisk -e -a 1 -d $N -n $N:$start:0 -t $N:$type -u $N:$guid ${name:+-c $N:"$name"} $DEV >> $LOG 2>&1; then
			ok=1
		fi
	fi
	if [ $ok = 0 ] && command -v sfdisk >/dev/null; then
		sfdisk --relocate gpt-bak-std $DEV >> $LOG 2>&1
		echo ", +" | sfdisk --no-reread --no-tell-kernel -q -N $N $DEV >> $LOG 2>&1 && ok=1
	fi
	sync
	if [ $ok = 0 ]; then log "não consegui mudar a tabela de partições"; exit 0; fi
	# the new size must start where the old one did
	if [ -r $SYS/$PNAME/start ] && command -v partx >/dev/null \
	   && partx -d --nr $N $DEV >> $LOG 2>&1 && partx -a --nr $N $DEV >> $LOG 2>&1; then
		sleep 1
		[ "$(cat $SYS/$PNAME/start 2>/dev/null)" = "$start" ] || { log "início mudou! parei"; exit 1; }
		log "partição $N agora com $(cat $SYS/$PNAME/size) setores"
	else
		log "o kernel só vê o tamanho novo depois de reiniciar: reiniciando"
		sync; reboot -f; sleep 30; exit 0
	fi
fi

# --- 2. file system --------------------------------------------------------
psize=$(cat $SYS/$PNAME/size)
fs=$(od -An -tu4 -j32 -N4 $PART 2>/dev/null | tr -d ' ')
bps=$(od -An -tu2 -j11 -N2 $PART 2>/dev/null | tr -d ' ')
[ -n "$fs" ] && [ -n "$bps" ] || exit 0
fs=$((fs * bps / 512))
[ $((psize - fs)) -gt $MIN_FREE ] || exit 0
log "sistema de arquivos com $fs setores numa partição de $psize: formatando de novo"

MKFS=$(command -v mkfs.fat || command -v mkfs.vfat)
[ -n "$MKFS" ] || { log "falta o mkfs.fat"; exit 0; }
M=/tmp/kpgx01-jogos; B=/tmp/kpgx01-jogos-copia
mkdir -p $M $B
fsck.fat -a $PART >> $LOG 2>&1
mount -t vfat $PART $M || { log "não montou a partição"; exit 0; }
used=$(du -sk $M | cut -f1)
room=$(df -k /tmp | awk 'NR==2{print $4}')
# the files wait in memory (/tmp): only when they are few (a new card)
if [ "$used" -gt 262144 ] || [ $((used * 2)) -gt "$room" ]; then
	log "a partição já tem ${used} KB de arquivos: não dá para guardar em memória, deixei como está"
	umount $M; exit 0
fi
cp -a $M/. $B/ || { log "falha ao copiar os arquivos"; umount $M; rm -rf $B; exit 0; }
count=$(find $B | wc -l)
umount $M
label=$(dd if=$PART bs=1 skip=71 count=11 2>/dev/null | tr -d ' \0')
[ "$label" = "NO NAME" ] || [ "$label" = NONAME ] && label=""
if ! $MKFS -F 32 ${label:+-n "$label"} $PART >> $LOG 2>&1; then
	log "mkfs falhou"
fi
mount -t vfat $PART $M || { log "não montou depois de formatar; arquivos em $B"; exit 1; }
cp -a $B/. $M/
sync
back=$(find $M | wc -l)
umount $M
log "formatado: $(cat $SYS/$PNAME/size) setores; $back de $count arquivos de volta"
[ "$back" = "$count" ] && rm -rf $B
exit 0
