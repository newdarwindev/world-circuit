#!/bin/sh
set -eu

usage() {
  cat >&2 <<'EOF'
Usage: run-linux-game.sh --bundle DIR --entry RELATIVE_PATH --image IMAGE [--display x11|headless] [--output DIR] [-- ARG...]

Runs an already-built Linux game from a read-only bundle in an already-present
OCI image. No image pull or package setup is performed. Arguments after -- are
passed directly to the game executable.
EOF
  exit 2
}

bundle=
entry=
image=
display=x11
output=
while [ "$#" -gt 0 ]; do
  case "$1" in
    --bundle) [ "$#" -ge 2 ] || usage; bundle=$2; shift 2 ;;
    --entry) [ "$#" -ge 2 ] || usage; entry=$2; shift 2 ;;
    --image) [ "$#" -ge 2 ] || usage; image=$2; shift 2 ;;
    --display) [ "$#" -ge 2 ] || usage; display=$2; shift 2 ;;
    --output) [ "$#" -ge 2 ] || usage; output=$2; shift 2 ;;
    --) shift; break ;;
    *) usage ;;
  esac
done
[ -n "$bundle" ] && [ -n "$entry" ] && [ -n "$image" ] || usage
case "$display" in x11|headless) ;; *) usage ;; esac
case "$entry" in /*|../*|*/../*|*/..) echo "entry must stay inside the game bundle" >&2; exit 2 ;; esac

bundle=$(cd "$bundle" 2>/dev/null && pwd -P) || { echo "game bundle not found" >&2; exit 2; }
game="$bundle/$entry"
[ -f "$game" ] && [ -x "$game" ] || { echo "game entry is missing or not executable: $entry" >&2; exit 2; }
if [ -z "$output" ]; then output="$bundle/out"; fi
mkdir -p "$output"
output=$(cd "$output" && pwd -P)

runtime=${OCI_RUNTIME:-}
if [ -z "$runtime" ]; then
  if command -v docker >/dev/null 2>&1; then runtime=docker
  elif command -v podman >/dev/null 2>&1; then runtime=podman
  else echo "need an existing Docker or Podman runtime" >&2; exit 2
  fi
fi
command -v "$runtime" >/dev/null 2>&1 || { echo "OCI runtime not found: $runtime" >&2; exit 2; }

run_game() {
  common="$(id -u):$(id -g)"
  if [ "$display" = x11 ]; then
  [ -n "${DISPLAY:-}" ] || { echo "DISPLAY is unset; use --display headless or start an approved X11 session" >&2; exit 2; }
  [ -d /tmp/.X11-unix ] || { echo "X11 socket directory /tmp/.X11-unix is unavailable" >&2; exit 2; }
  if [ -n "${XAUTHORITY:-}" ]; then
    [ -f "$XAUTHORITY" ] || { echo "XAUTHORITY does not name a file" >&2; exit 2; }
    exec timeout 300s "$runtime" run --pull=never --rm --network=none --read-only \
      --cpus=2 --memory=2g --pids-limit=96 --cap-drop=ALL --security-opt=no-new-privileges \
      --tmpfs /tmp:rw,nosuid,nodev,size=128m --user "$common" --env HOME=/tmp \
      --env "DISPLAY=$DISPLAY" --env XAUTHORITY=/run/game.Xauthority \
      --mount "type=bind,src=$bundle,dst=/game,readonly" \
      --mount "type=bind,src=$output,dst=/output,rw" \
      --mount type=bind,src=/tmp/.X11-unix,dst=/tmp/.X11-unix,readonly \
      --mount "type=bind,src=$XAUTHORITY,dst=/run/game.Xauthority,readonly" \
      --entrypoint "/game/$entry" "$image" "$@"
  fi
  exec timeout 300s "$runtime" run --pull=never --rm --network=none --read-only \
    --cpus=2 --memory=2g --pids-limit=96 --cap-drop=ALL --security-opt=no-new-privileges \
    --tmpfs /tmp:rw,nosuid,nodev,size=128m --user "$common" --env HOME=/tmp \
    --env "DISPLAY=$DISPLAY" \
    --mount "type=bind,src=$bundle,dst=/game,readonly" \
    --mount "type=bind,src=$output,dst=/output,rw" \
    --mount type=bind,src=/tmp/.X11-unix,dst=/tmp/.X11-unix,readonly \
    --entrypoint "/game/$entry" "$image" "$@"
fi
  exec timeout 300s "$runtime" run --pull=never --rm --network=none --read-only \
    --cpus=2 --memory=2g --pids-limit=96 --cap-drop=ALL --security-opt=no-new-privileges \
    --tmpfs /tmp:rw,nosuid,nodev,size=128m --user "$common" --env HOME=/tmp \
    --mount "type=bind,src=$bundle,dst=/game,readonly" \
    --mount "type=bind,src=$output,dst=/output,rw" \
    --entrypoint "/game/$entry" "$image" "$@"
}

run_game "$@"
