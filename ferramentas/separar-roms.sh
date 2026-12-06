#!/bin/bash
# Copia do backup do cartão de fábrica só os jogos de arcade escolhidos
# (lista abaixo) para uma pasta no PC, já na arrumação do MeuKPGX01:
#
#   <saida>/roms/neogeo/   jogos de Neo Geo   -> no MinUI: "Neo Geo"
#   <saida>/roms/fbneo/    outros fliperamas  -> no MinUI: "Arcade"
#   <saida>/roms/minui/Bios/FBN/...           BIOS do Neo Geo (neogeo.zip)
#
# Cada pasta ganha um map.txt com o nome bonito de cada jogo (o MinUI mostra
# "Garou: Mark of the Wolves" em vez de "garou").
#
# Uso (no PC):
#   sudo ferramentas/separar-roms.sh <backup-do-cartao.img> [pasta-de-saida]
#
# Depois é só copiar a pasta "roms" de dentro da saída para a partição
# grande do cartão (a das ROMs), juntando com a que já existe lá.
# O backup não é alterado (é aberto só para leitura).
set -euo pipefail

ORIG=${1:-}; OUTDIR=${2:-roms-selecionadas}
die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "rode com sudo"
[ -f "$ORIG" ] || die "backup não encontrado: $ORIG"
for t in losetup sfdisk mount umount python3 find; do command -v $t >/dev/null || die "falta o programa $t"; done

# pasta|arquivo|nome no MinUI[|romset pai]
# (o "pai" é o romset que um clone usa para completar os arquivos dele;
#  o pai também é um jogo, e aparece na lista com o nome entre parênteses)
LISTA=$(cat <<'EOF'
neogeo|garou.zip|Garou: Mark of the Wolves
neogeo|lastbld2.zip|The Last Blade 2
neogeo|wjammers.zip|Windjammers
neogeo|turfmast.zip|Neo Turf Masters
neogeo|blazstar.zip|Blazing Star
neogeo|pulstar.zip|Pulstar
neogeo|twinspri.zip|Twinkle Star Sprites
neogeo|magdrop3.zip|Magical Drop III
neogeo|pbobblen.zip|Puzzle Bobble
neogeo|shocktro.zip|Shock Troopers
neogeo|shocktr2.zip|Shock Troopers: 2nd Squad
neogeo|tophuntr.zip|Top Hunter
neogeo|neobombe.zip|Neo Bomberman
neogeo|wh2.zip|World Heroes 2
neogeo|whp.zip|World Heroes Perfect
neogeo|rbff2.zip|Real Bout Fatal Fury 2
neogeo|breakrev.zip|Breakers Revenge
neogeo|wakuwak7.zip|Waku Waku 7
neogeo|ninjamas.zip|Ninja Master's
neogeo|sengoku3.zip|Sengoku 3
neogeo|mutnat.zip|Mutation Nation
neogeo|burningf.zip|Burning Fight
neogeo|roboarmy.zip|Robo Army
neogeo|sonicwi2.zip|Aero Fighters 2
neogeo|sonicwi3.zip|Aero Fighters 3
neogeo|viewpoin.zip|Viewpoint
neogeo|lresort.zip|Last Resort
neogeo|preisle2.zip|Prehistoric Isle 2
neogeo|spinmast.zip|Spin Master
neogeo|bjourney.zip|Blue's Journey
neogeo|lbowling.zip|League Bowling
fbneo|puckman.zip|Pac-Man
fbneo|mspacman.zip|Ms. Pac-Man
fbneo|galaga.zip|Galaga
fbneo|dkong.zip|Donkey Kong
fbneo|dkongjr.zip|Donkey Kong Jr.
fbneo|frogger.zip|Frogger
fbneo|digdug.zip|Dig Dug
fbneo|bublbobl.zip|Bubble Bobble
fbneo|snowbros.zip|Snow Bros.
fbneo|tetris.zip|Tetris
fbneo|pbobble.zip|Puzzle Bobble (Taito)
fbneo|arkanoid.zip|Arkanoid
fbneo|spang.zip|Super Pang
fbneo|contra.zip|Contra
fbneo|simpsons.zip|The Simpsons
fbneo|tmnt.zip|Teenage Mutant Ninja Turtles
fbneo|tmnt2.zip|Turtles in Time
fbneo|goldnaxe.zip|Golden Axe
fbneo|ddragon.zip|Double Dragon
fbneo|nbajam.zip|NBA Jam
fbneo|mk.zip|Mortal Kombat
fbneo|mk2.zip|Mortal Kombat II
fbneo|outrun.zip|Out Run
fbneo|rtype.zip|R-Type
fbneo|rtype2.zip|R-Type II
fbneo|gradius.zip|Gradius
fbneo|raiden.zip|Raiden
fbneo|rthunder.zip|Rolling Thunder
fbneo|aliens.zip|Aliens
fbneo|xmen.zip|X-Men
fbneo|wboy.zip|Wonder Boy
fbneo|wb3.zip|Wonder Boy III: Monster Lair
fbneo|shinobi.zip|Shinobi
fbneo|shdancer.zip|Shadow Dancer
fbneo|rastan.zip|Rastan
fbneo|toki.zip|Toki
fbneo|rodland.zip|Rod-Land
fbneo|liquidk.zip|Liquid Kids
fbneo|joemacr.zip|Joe & Mac Returns
fbneo|ssriders.zip|Sunset Riders
fbneo|vendetta.zip|Vendetta
fbneo|viostorm.zip|Violent Storm
fbneo|captaven.zip|Captain America and the Avengers
fbneo|uccops.zip|Undercover Cops
fbneo|nslasher.zip|Night Slashers
fbneo|rtypeleo.zip|R-Type Leo
fbneo|raidendx.zip|Raiden DX
fbneo|ddpdoj.zip|DoDonPachi Dai-Ou-Jou|ddp3.zip:DoDonPachi III
fbneo|bgaregga.zip|Battle Garegga
fbneo|outzone.zip|Out Zone
fbneo|metalb.zip|Metal Black
fbneo|gunbird.zip|Gunbird
fbneo|aerofgt.zip|Aero Fighters
fbneo|chasehq.zip|Chase H.Q.
fbneo|shangon.zip|Super Hang-On
fbneo|paperboy.zip|Paperboy
fbneo|punchout.zip|Punch-Out!!
fbneo|trackfld.zip|Track & Field
fbneo|robotron.zip|Robotron: 2084
fbneo|joust.zip|Joust
fbneo|qbert.zip|Q*bert
fbneo|mappy.zip|Mappy
fbneo|bombjack.zip|Bomb Jack
fbneo|pengo.zip|Pengo
fbneo|gyruss.zip|Gyruss
fbneo|tempest.zip|Tempest
fbneo|rampart.zip|Rampart
fbneo|gauntlet.zip|Gauntlet
fbneo|smashtv.zip|Smash T.V.
fbneo|tapper.zip|Tapper
fbneo|bubbles.zip|Bubbles
fbneo|snowbro2.zip|Snow Bros. 2
fbneo|bublbob2.zip|Bubble Bobble 2
fbneo|puyo.zip|Puyo Puyo
fbneo|blockout.zip|Block Out
EOF
)

WORK=$(mktemp -d /tmp/separar-roms.XXXX)
cleanup() {
	set +e
	for m in "$WORK"/m*; do mountpoint -q "$m" && umount "$m"; done
	for l in $(losetup -j "$ORIG" | cut -d: -f1); do losetup -d "$l"; done
	rm -rf "$WORK"
}
trap cleanup EXIT

echo "== Abrindo o backup (somente leitura)"
sfdisk -d "$ORIG" 2>/dev/null | python3 -c '
import re, sys
for line in sys.stdin:
    m = re.match(r"^\S*?(\d+) : start=\s*(\d+), size=\s*(\d+)", line)
    if m: print(m.group(1), m.group(2), m.group(3))' > "$WORK/parts.txt"
ROMSDIR=""; BIOSDIR=""
while read -r n start size; do
	l=$(losetup -f --show -r -o $((start*512)) --sizelimit $((size*512)) "$ORIG")
	mkdir -p "$WORK/m$n"
	if mount -o ro "$l" "$WORK/m$n" 2>/dev/null || mount -o ro,noload "$l" "$WORK/m$n" 2>/dev/null; then
		[ -d "$WORK/m$n/roms" ] && ROMSDIR="$WORK/m$n/roms"
		[ -d "$WORK/m$n/bios" ] && [ -f "$WORK/m$n/system/batocera.conf" ] && BIOSDIR="$WORK/m$n/bios"
	fi
done < "$WORK/parts.txt"
[ -n "$ROMSDIR" ] || die "não achei a partição de ROMs no backup"
echo "ROMs do backup: $(ls "$ROMSDIR" | wc -l) pastas de sistemas"

# where to look for each kind of game, in this order
search_dirs() {
	case "$1" in
		neogeo) echo neogeo fbneo arcade mame ;;
		*)      echo mame arcade fbneo neogeo ;;
	esac
}
find_rom() { # <kind> <file>: first match, ignoring upper/lower case
	local d f
	for d in $(search_dirs "$1"); do
		[ -d "$ROMSDIR/$d" ] || continue
		f=$(find "$ROMSDIR/$d" -maxdepth 3 -type f -iname "$2" -print -quit)
		[ -n "$f" ] && { echo "$f"; return 0; }
	done
	return 1
}

mkdir -p "$OUTDIR/roms/neogeo" "$OUTDIR/roms/fbneo" "$OUTDIR/roms/minui/Bios/FBN/fbneo"
: > "$OUTDIR/roms/neogeo/map.txt"; : > "$OUTDIR/roms/fbneo/map.txt"
FALTAM=""; ok=0
echo "== Copiando"
while IFS='|' read -r kind file name parent; do
	[ -n "$file" ] || continue
	if src=$(find_rom "$kind" "$file"); then
		cp "$src" "$OUTDIR/roms/$kind/$file"
		printf '%s\t%s\n' "$file" "$name" >> "$OUTDIR/roms/$kind/map.txt"
		printf '  %-40s <- %s\n' "$name" "${src#$ROMSDIR/}"
		ok=$((ok+1))
		if [ -n "$parent" ]; then
			pfile=${parent%%:*}; pname=${parent#*:}
			if psrc=$(find_rom "$kind" "$pfile"); then
				cp "$psrc" "$OUTDIR/roms/$kind/$pfile"
				printf '%s\t%s\n' "$pfile" "$pname" >> "$OUTDIR/roms/$kind/map.txt"
				printf '  %-40s <- %s (necessário para %s)\n' "$pname" "${psrc#$ROMSDIR/}" "$name"
			else
				FALTAM="$FALTAM\n  $pfile, sem ele $name não abre"
			fi
		fi
	else
		FALTAM="$FALTAM\n  $name ($file)"
	fi
done <<< "$LISTA"

# Neo Geo BIOS: from the ROMs folder or the SHARE bios folder
bios=""
for d in "$ROMSDIR/neogeo" "$ROMSDIR/fbneo" "$ROMSDIR/mame" "$BIOSDIR/fbneo" "$BIOSDIR"; do
	[ -n "$d" ] && [ -f "$d/neogeo.zip" ] && { bios="$d/neogeo.zip"; break; }
done
if [ -n "$bios" ]; then
	cp "$bios" "$OUTDIR/roms/minui/Bios/FBN/neogeo.zip"
	cp "$bios" "$OUTDIR/roms/minui/Bios/FBN/fbneo/neogeo.zip"
	echo "BIOS do Neo Geo: neogeo.zip"
else
	FALTAM="$FALTAM\n  BIOS do Neo Geo (neogeo.zip): os jogos de Neo Geo não abrem sem ela"
fi

[ -n "${SUDO_USER:-}" ] && chown -R "$SUDO_USER": "$OUTDIR"
echo
echo "$ok jogos copiados para $OUTDIR/roms ($(du -sh "$OUTDIR" | cut -f1))."
[ -n "$FALTAM" ] && echo -e "Não encontrados no backup:$FALTAM"
echo
echo "Agora copie a pasta $OUTDIR/roms para a partição grande do cartão (a das ROMs),"
echo "juntando com a pasta roms que já existe lá."
