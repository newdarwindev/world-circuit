#!/bin/sh
# World Circuit private offline launcher. No network or dependency setup.
set -eu
umask 077
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
if [ -f "$here/project/project.godot" ]; then
  tree="$here"
elif [ -f "$here/../project/project.godot" ]; then
  tree=$(CDPATH='' cd "$here/.." && pwd -P)
else
  echo "World Circuit needs the complete extracted folder." >&2
  exit 2
fi
case "$(uname -s)" in
  Darwin) engine="$tree/Engine/Godot.app/Contents/MacOS/Godot" ;;
  Linux) engine="$tree/Engine/godot" ;;
  *) echo "Use bridge/World-Circuit.html for the offline browser edition." >&2; exit 2 ;;
esac
engine=${GODOT_BIN:-"$engine"}
if [ ! -x "$engine" ]; then
  echo "The bundled Godot executable is missing. Extract the full archive with file permissions intact, or set GODOT_BIN." >&2
  exit 2
fi
if [ -z "${WC_NODE:-}" ]; then
  node_path=$(command -v node || true)
  if [ ! -x "$node_path" ]; then
    for file in "${HOME:-/nonexistent}/.local/bin/node" /opt/homebrew/bin/node /usr/local/bin/node /usr/bin/node; do
      if [ -x "$file" ]; then node_path=$file; break; fi
    done
  fi
  export WC_NODE=$node_path
fi
if [ ! -x "$WC_NODE" ] || [ ! -r "$tree/bridge/node_modules/playwright-core/index.js" ]; then
  echo "The screening room and editor are available. To play without a working Node bridge, open bridge/World-Circuit.html." >&2
fi
cd "$tree"
case "${1:-}" in
  --verify-engine) exec "$engine" --headless --audio-driver Dummy --version ;;
  --check-source) exec "$engine" --headless --audio-driver Dummy --path "$tree/project" --check-only -s res://app/stage.gd ;;
  --check-arcade) exec "$engine" --headless --audio-driver Dummy --path "$tree/project" -s res://qa/pipe.gd ;;
  --check-map)
    shift
    test "$#" -eq 1 && test -d "$1" || { echo "Provide an existing absolute QA output directory."; exit 2; }
    exec "$engine" --path "$tree/project" --resolution 1272x832 --quit-after 7200 -s res://qa/map.gd -- --qa --out "$1" --start-game ;;
esac
if [ "$#" -eq 0 ]; then set -- --meeting; fi
case "$1" in
  --meeting|--director|--shift|--open-studio|--stean|--showcase|--observer)
    exec "$engine" --path "$tree/project" res://floor/room.tscn -- "$@" ;;
esac
exec "$engine" --path "$tree/project" -- "$@"
