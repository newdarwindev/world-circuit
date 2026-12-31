# Offline Meeting Studio stage

`offline.py` builds a portable stage from tracked blobs in a local Git
revision. It does not read the worktree, so untracked files and local edits
cannot enter the result. Paths under `native/` are preserved. The generated
`MANIFEST.json` records the resolved commit and SHA-256, size, mode, and Git
blob ID for each tracked file; generated documentation receives a SHA-256 row.
The manifest does not hash itself.

## Build

From the repository root, provide a local revision and output outside the
checkout:

```sh
python3 native/release/offline.py --revision <commit-or-ref> --out /path/to/stage
python3 native/release/offline.py --revision <commit-or-ref> --archive /path/to/stage.zip
```

You can provide both `--out` and `--archive`. ZIP entries are sorted and use
fixed timestamps and Unix modes, so the same revision produces the same
archive bytes. Existing non-empty stage directories and existing archives are
preserved. The builder needs Python 3.10+ and Git; it has no Python package
dependencies.

Inspect without writing:

```sh
python3 native/release/offline.py --revision <commit-or-ref> --dry-run
python3 native/release/offline.py --revision <commit-or-ref> --check
```

`--dry-run` lists selected paths and hashes. `--check` validates required
files and direct `res://` references, then reports the deterministic archive
digest. The explicit inclusion rules are in `offline.py`.

## Runtime contents

The original `launch/Play.command` and the project's `project.godot` and
`floor/room.tscn` entrypoints are copied byte-for-byte from the selected Git
revision. The stage contains the Meeting Studio, its runtime assets and Cinema
material, Godot notices and font license, project adapters, and tracked Gnus,
Stean, Roleplay, and insert adapter source. Files consumed by Godot through
`res://partners/...` are mirrored into `project/partners/`, with their original
native paths recorded in the manifest. It excludes private Roleplay
library code, generated seat-page HTML, private R1 plates, generated screening
frame buffers, QA output, ASR models, caches, and dependency trees. The
project's plate and screening fallbacks remain available.

The engine is not bundled. Use the original launcher with `GODOT_BIN` set to
an installed Godot 4.5.1 executable when the launcher's default engine path is
unavailable. Live browser rounds also require Node.js 20+, local Chrome or
Chromium, and the `playwright-core` version declared by the bridge lockfile.
Those tools and packages are not bundled or installed; recorded silent Cinema
material and the Meeting Studio remain in the stage.

The source entrypoints retain their original contents. This stage includes no
untracked private/generated files. Owners can separately regenerate any
optional private or generated partner variant from its approved local source.

## Tests

Run synthetic-tree tests without changing project files:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s native/release -p 'test_*.py'
```
