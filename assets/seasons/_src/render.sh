#!/usr/bin/env bash
# Baut die Saison-Szenen neu und prüft sie.
#
#   assets/seasons/_src/render.sh [season ...]
#   assets/seasons/_src/render.sh --preview <dir> [season ...]   dazu Kontaktbogen und Ebenenbögen in <dir>
#
# scenes.py schreibt je Saison assets/seasons/<season>/: Hintergründe (Hochformat 390x844 mit 2x, Querformat
# 1280x800 mit 1,5x), die bewegten Teile als WebP mit Transparenz und scene.json. check.py prüft das Ergebnis.
# Braucht python3, rsvg-convert und ImageMagick 7 (magick).
set -euo pipefail

src="$(cd "$(dirname "$0")" && pwd)"
preview=()
if [[ "${1:-}" == "--preview" ]]; then
  preview=(--preview "$2")
  shift 2
fi
python3 "$src/scenes.py" "$@"
python3 "$src/check.py" "${preview[@]}" "$@"
