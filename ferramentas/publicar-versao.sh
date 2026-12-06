#!/bin/bash
# Publica uma versão do MeuKPGX01 na página de versões (Releases) do GitHub.
#
# Uso (no PC, SEM sudo, com o gh logado na conta dona do repositório):
#   ferramentas/publicar-versao.sh <versão> <imagem.img.xz> <cartao.zip>
#   ex.: ferramentas/publicar-versao.sh v1.0 MeuKPGX01-v1.0.img.xz cartao.zip
#
# Sobe a imagem, os arquivos do MinUI e as somas SHA-256, com o texto de
# docs/versao-<versão>.md (ou um texto padrão, se ele não existir).
set -euo pipefail

TAG=${1:-}; IMG=${2:-}; ZIP=${3:-}
REPO=idelmiro/MeuKPGX01
die() { echo "ERRO: $*" >&2; exit 1; }
[ "$(id -u)" != 0 ] || die "rode sem sudo (o gh usa o login do seu usuário)"
[ -n "$TAG" ] && [ -f "$IMG" ] && [ -f "$ZIP" ] || die "uso: $0 <versão> <imagem.img.xz> <cartao.zip>"
case "$IMG" in *.img.xz) ;; *) die "a imagem deve ser o arquivo .img.xz" ;; esac
command -v gh >/dev/null || die "falta o gh (GitHub CLI). No Bazzite: brew install gh ; depois: gh auth login"
gh auth status >/dev/null 2>&1 || die "o gh não está logado. Rode: gh auth login"
xz -t "$IMG" || die "a imagem está corrompida"

DIR=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
# names on the release page
cp --reflink=auto "$IMG" "$WORK/MeuKPGX01-$TAG.img.xz"
cp "$ZIP" "$WORK/MeuKPGX01-$TAG-cartao.zip"
(cd "$WORK" && sha256sum MeuKPGX01-$TAG.img.xz MeuKPGX01-$TAG-cartao.zip > SHA256SUMS.txt)

NOTES="$DIR/docs/versao-$TAG.md"
if [ ! -f "$NOTES" ]; then
	NOTES="$WORK/notas.md"
	printf 'MeuKPGX01 %s para o KNUP KP-GX01.\n\nVeja o LEIA-ME do repositório para gravar e usar.\n' "$TAG" > "$NOTES"
fi

echo "Publicando $TAG em $REPO:"
ls -lh "$WORK"/MeuKPGX01-* "$WORK/SHA256SUMS.txt"
gh release create "$TAG" --repo "$REPO" --title "MeuKPGX01 $TAG" --notes-file "$NOTES" \
	"$WORK/MeuKPGX01-$TAG.img.xz" "$WORK/MeuKPGX01-$TAG-cartao.zip" "$WORK/SHA256SUMS.txt"
echo "Pronto: https://github.com/$REPO/releases/tag/$TAG"
