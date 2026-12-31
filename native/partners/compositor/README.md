# Director’s Cut stage compositor

`stage_room.py` provides a CPU-only, local frame compositor for two game-owned
PNG sources. Its persistent `Studio` owns one FFmpeg process and one filter
thread. Each `compose(a_bytes, b_bytes)` sends one frame for each independent
source and returns a PNG at 640×480. Each input is PNG bytes no larger than
1920×1080 and 12 MiB, or `None` to slate just that source. Calls are serialized
and capped at the upstream fixture rate of 15 frames per second. `close()`
ends the process. Use the context manager to guarantee cleanup.

```python
from stage_room import Studio

with Studio() as studio:
    raw_bytes = studio.compose(a_bytes, b_bytes)
```

The command line composes local file inputs with source-specific slates:

```sh
python3 -B native/partners/compositor/stage_room.py \
  --a native/evidence/arenas02/camera-tag-controls.png \
  --b native/evidence/arenas01/windowball-controls.png \
  --out native/evidence/compositor-proof/camera-tag-windowball.png
```

Pass `--a -` or `--b -` for only that source's slate. The output uses the
upstream tested 640×480 room, two nonoverlapping TV rectangles, bezel and
keyed synthetic foreground geometry. No camera frame, real call, desktop
capture, audio, network or service is involved.

## Dependency and rights

The adapter imports, rather than copies, `room.py` and `fixture.py` from the
local `~/work/meeting-camera-compositor` checkout. Their SHA-256
hashes are pinned in `stage_room.py`; a mismatch stops construction. It also
checks the installed FFmpeg version is 9.1. No license file was present at the
upstream checkout root, so these modules remain an installed local dependency
and are not bundled here. The adapter and this compositor integration are
project-owned under this directory.

## Verification

```sh
umask 077
python3 -B -m unittest discover -s \
  native/partners/compositor -p 'test_*.py' -v
python3 -B native/partners/compositor/qualify.py
```

Tests use the actual `arenas02/camera-tag-controls.png` and
`arenas01/windowball-controls.png` frames and their corresponding started
frames. They check each source can change while the other remains pixel-identical,
each `None` input slates only its own TV, source-aspect crop, foreground
occlusion, room/bezel locations and input bounds. `qualify.py` saves PNG proof
frames and a JSON report under `native/evidence/compositor-proof/`.
