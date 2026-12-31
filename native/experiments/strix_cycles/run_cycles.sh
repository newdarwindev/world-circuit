#!/bin/sh
set -eu

base="$(cd "$(dirname "$0")" && pwd)"
asset="$base/../../project/cast/owl.glb"
blender_sha256=8cc3997ca2148a43187ca625f150b41bd3ef7c2991988725a34b46cbf25ba82f

test -x "$base/runtime/blender"
test -d "$base/runtime-deps/usr/lib/x86_64-linux-gnu"
test -f "$asset"
printf '%s  %s\n' "$blender_sha256" "$base/blender-4.5.8-linux-x64.tar.xz" | sha256sum --check

rc=0
timeout 180s docker run --pull=never --rm \
  --device nvidia.com/gpu=all \
  --network none --read-only --cpus=2 --memory=6g --pids-limit=128 \
  --tmpfs /tmp:rw,nosuid,nodev,size=256m \
  --user "$(id -u):$(id -g)" --env HOME=/tmp \
  --env LD_LIBRARY_PATH=/opt/deps/usr/lib/x86_64-linux-gnu \
  --mount "type=bind,src=$base/runtime,dst=/opt/blender,readonly" \
  --mount "type=bind,src=$base/runtime-deps,dst=/opt/deps,readonly" \
  --mount "type=bind,src=$base,dst=/work" \
  --mount "type=bind,src=$asset,dst=/input/owl.glb,readonly" \
  ubuntu:24.04 /opt/blender/blender --background --threads 2 \
  --python /work/render_owl_cycles.py -- \
  /input/owl.glb /work/owl_cycles.blend /work/owl_cycles.png \
  > "$base/render.log" 2>&1 || rc=$?
cat "$base/render.log"
exit "$rc"
