#!/bin/bash
# Publica uma versão do MeuKPGX01 no GitHub com a imagem completa.
#
# Se a versão ainda não existe, cria (com a tag vX.Y e o texto de
# docs/versao-vX.Y.md); o GitHub Actions, disparado pela tag nova, compila o
# MinUI e acrescenta o cartao.zip. Se ela já existe, só anexa a imagem.
#
# Uso (no PC, SEM sudo, com o gh logado na conta dona do repositório):
#   ferramentas/publicar-versao.sh <versão> <imagem.img.xz>
#   ex.: ferramentas/publicar-versao.sh v1.0 MeuKPGX01-v1.0.img.xz
#
# Sem o gh, dá para fazer pelo site: na página da versão, "Edit" e arrastar
# o arquivo .img.xz para a área de anexos.
set -euo pipefail

TAG=${1:-}; IMG=${2:-}
REPO=idelmiro/MeuKPGX01
die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" != 0 ] || die "rode sem sudo (o gh usa o login do seu usuário)"
[ -n "$TAG" ] && [ -f "$IMG" ] || die "uso: $0 <versão> <imagem.img.xz>"
case "$IMG" in *.img.xz) ;; *) die "a imagem deve ser o arquivo .img.xz" ;; esac
command -v gh >/dev/null || die "falta o gh (GitHub CLI). No Bazzite: brew install gh ; depois: gh auth login"
gh auth status >/dev/null 2>&1 || die "o gh não está logado. Rode: gh auth login"
echo "Conferindo a imagem..."; xz -t "$IMG" || die "a imagem está corrompida"

WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
NAME="MeuKPGX01-$TAG.img.xz"
ln -s "$(realpath "$IMG")" "$WORK/$NAME"
(cd "$WORK" && sha256sum "$NAME") > "$WORK/$NAME.sha256"
cat "$WORK/$NAME.sha256"
if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
	gh release upload "$TAG" --repo "$REPO" --clobber "$WORK/$NAME" "$WORK/$NAME.sha256"
else
	# creates the tag on main too; the GitHub Actions run started by the new
	# tag then adds the cartao.zip to this same version
	NOTES="$(cd "$(dirname "$0")/.." && pwd)/docs/versao-$TAG.md"
	[ -f "$NOTES" ] || { NOTES="$WORK/notas.md"; echo "MeuKPGX01 $TAG para o KNUP KP-GX01." > "$NOTES"; }
	gh release create "$TAG" --repo "$REPO" --target main --title "MeuKPGX01 $TAG" --notes-file "$NOTES" \
		"$WORK/$NAME" "$WORK/$NAME.sha256"
fi
echo "Pronto: https://github.com/$REPO/releases/tag/$TAG"
