#!/usr/bin/env bash
# UNDERWORLD - THE AMERICAN DREAM: starts the game on Linux.
# GitHub takes 100 MB per file at most, so the big game file is stored in parts. The first start joins them.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

join() {  # file, exact size in bytes
  if [[ -f $1 && $(stat -c %s "$1") == "$2" ]]; then return; fi
  echo "Erster Start: $1 wird zusammengesetzt. Bitte kurz warten ..."
  cat teile/"$1".* > "$1.tmp"
  if [[ $(stat -c %s "$1.tmp") != "$2" ]]; then
    rm -f "$1.tmp"
    echo "Fehler: Der Download ist unvollstaendig ($1). Bitte noch einmal herunterladen." >&2
    exit 1
  fi
  mv "$1.tmp" "$1"
}

join Underworld.pck 747917220
chmod +x Underworld.x86_64
exec ./Underworld.x86_64 "$@"
