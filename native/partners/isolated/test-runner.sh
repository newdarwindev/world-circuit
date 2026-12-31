#!/bin/sh
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/bundle/bin" "$tmp/out" "$tmp/mock"
cat >"$tmp/bundle/bin/game" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$tmp/bundle/bin/game"
cat >"$tmp/mock/oci" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" >"$OCI_ARGS"
EOF
chmod +x "$tmp/mock/oci"
export OCI_ARGS="$tmp/args"
OCI_RUNTIME="$tmp/mock/oci" "$here/run-linux-game.sh" \
  --bundle "$tmp/bundle" --entry bin/game --image local/game:proof \
  --display headless --output "$tmp/out" -- --render-one-frame

has() { grep -F -x -- "$1" "$tmp/args" >/dev/null; }
has run
has --pull=never
has --network=none
has --read-only
has --cap-drop=ALL
has --security-opt=no-new-privileges
has --memory=2g
has --cpus=2
has --pids-limit=96
bundle_real=$(cd "$tmp/bundle" && pwd -P)
out_real=$(cd "$tmp/out" && pwd -P)
has "type=bind,src=$bundle_real,dst=/game,readonly"
has "type=bind,src=$out_real,dst=/output,rw"
has --entrypoint
has /game/bin/game
has local/game:proof
has --render-one-frame
if grep -F -x -- --pull=always "$tmp/args" >/dev/null; then
  echo 'unexpected image pull policy' >&2
  exit 1
fi
echo 'isolated runner argument checks passed'
