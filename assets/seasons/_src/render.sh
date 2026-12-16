#!/usr/bin/env bash
# Rendert die Saison-Hintergründe: scenes.py schreibt SVGs, rsvg-convert macht PNG, magick WebP.
#
#   assets/seasons/_src/render.sh [season ...]
#
# Hochformat 390x844 mit 2x (780x1688), Querformat 1280x800 mit 1,5x (1920x1200).
# Ergebnis: assets/seasons/<season>_<light|dark>_<portrait|landscape>.webp
# Braucht python3, rsvg-convert und ImageMagick 7 (magick).
set -euo pipefail

src="$(cd "$(dirname "$0")" && pwd)"
out="$(dirname "$src")"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

python3 "$src/scenes.py" "$tmp" "$@"
for svg in "$tmp"/*.svg; do
  name="$(basename "$svg" .svg)"
  case "$name" in
    *_portrait) zoom=2 ;;
    *) zoom=1.5 ;;
  esac
  rsvg-convert -z "$zoom" "$svg" -o "$tmp/$name.png"
  magick "$tmp/$name.png" -strip -define webp:method=6 -quality 82 "$out/$name.webp"
  echo "$name $(($(wc -c <"$out/$name.webp") / 1024)) KB"
done
