#!/usr/bin/env bash
# Publica en la rama «actualizaciones» lo que haya en la carpeta $1 (sin tocar el resto).
#   ci/publicar_feed.sh <carpeta_con_cambios> "<mensaje>"
# Necesita GH_TOKEN (el token del workflow, con permiso contents: write) y GITHUB_REPOSITORY.
set -euo pipefail
CAMBIOS="$(cd "$1" && pwd)"; MENSAJE="$2"
FEED="$(mktemp -d)"
cd "$FEED"
git init -q
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git remote add origin "${FEED_REMOTE:-https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git}"
if git fetch -q --depth 1 origin actualizaciones; then
  git checkout -q -B actualizaciones FETCH_HEAD
else
  git checkout -q --orphan actualizaciones
  printf '# Actualizaciones automáticas\n\nRama escrita por los workflows. No se edita a mano: ver docs/ACTUALIZACIONES.md en main.\n' > README.md
fi
cp -R "$CAMBIOS"/. .
git add -A
if git diff --cached --quiet; then
  echo "Sin cambios que publicar"
  exit 0
fi
git commit -q -m "$MENSAJE"
git push -q origin actualizaciones
echo "Publicado en la rama actualizaciones: $MENSAJE"
