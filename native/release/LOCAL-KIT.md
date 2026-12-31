# Owner-local Meeting Studio kit

This is a private, reproducible local stage for the full Meeting Studio and
PB-01 seat workflow. It is built from a specified local Git revision plus a
small, explicit set of locally generated files. It is never a public-release
builder.

## Build and inspect

From the repository root:

```sh
python3 native/release/local_kit.py --repo . --revision <commit-or-ref> --out /path/to/new-local-kit
python3 native/release/local_kit.py --repo . --revision <commit-or-ref> --dry-run
python3 native/release/local_kit.py --repo . --revision <commit-or-ref> --check
```

The stage path must not already exist. `--dry-run` and `--check` do not write.
The builder requires Python 3.10+ and Git, and does not use the network. It
validates the local files listed in `offline.LOCAL_OVERLAY_PATHS` and rejects
symlinks and unexpected siblings. It copies the locked `playwright-core`
package only when the exact version declared by the bridge is present.
If it is absent, the builder still stages the Studio
and marks the live browser seat unavailable. It does not copy other
`node_modules` packages or browser binaries.

## Layout and launch

The full tracked public stage is retained below `native/`, including its
original `native/MANIFEST.json` byte-for-byte. This preserves the source
layout expected by `launch/Play.command`, `floor/workspace.gd`, and
`bridge/workspace.cjs`. The `LOCAL-MANIFEST.json` at the kit root contains the
merged SHA-256 inventory, the public manifest digest, source revision, file
modes, local input hashes, and generated-file redaction counts.

Run `native/launch/Play.command`. Set `GODOT_BIN` to an installed Godot 4.5.1
executable if the launcher's default `Engine/` path is unavailable. Node.js 20+
and a system Chrome or Chromium are also needed for the live seat. Set
`WC_NODE` or `WC_CHROME` when automatic discovery does not find them. The kit
does not bundle or install Godot, Node.js, or a browser.

The launcher’s headless `--check-arcade` probe uses `native/project/qa/pipe.gd`.
The visible `--check-map` tour uses `map.gd` and its base script `playback.gd`
from that same directory. It requires an existing absolute output directory
for screenshots and its report. Both checks need the live browser bridge.
The builder checks their script paths without launching either check. It
excludes every other file under `native/project/qa/`.

The kit adds the locally generated PB-01 Stean page, Harbor SVGs and cue graph,
WCSeat page and fixture selector, Paper Bay partner data, and the pinned
Conduit wasm. It also adds the two tracked Conduit-pinned game source files
and the tracked synthetic HTTP-film server with its MJPEG and MP4 fixture
inputs. Those fixtures are original synthetic silent material; no user
recordings are copied. The public stage already carries the source adapters,
license notices, and `http_film.gd` client.

Absolute `/Users/...` and `/home/...` strings are redacted only in generated
local derivatives. The manifest records source and staged hashes for each.
Tracked public files and their contents remain unchanged. Generic tilde-based
provenance metadata in tracked public source is retained. The local seat
fixture-builder is source-only and keeps its existing behavior; it is not run
by this packager.

## Optional Gnus Fleet Workbench

The owner-local kit can include the installed `0.7.0-preview.2` pilot from
`native/partners/gnus/vendor/0.7.0-preview.2/`. Keep this directory out of Git
and keep any kit or archive containing it private. The supplied package has
no license declaration. Running the integration also requires local Emacs
with Gnus.

The builder reads the version, revision and manifest SHA-256 from the selected
Git revision's `native/partners/gnus/run.py` without executing it. It verifies
`native-manifest.json` and the hashes of exactly 52 listed files, including
the package's fictional message fixtures. Missing or modified files, unexpected
entries, symbolic links and hard-linked files stop the build. The builder
does not copy a Gnus profile, real messages, service outputs or local state.

If the version directory is absent, the kit still builds. The `gnus_workbench`
entry in `--check` output and `LOCAL-MANIFEST.json` reports `unavailable`.
A verified package reports `verified`, its manifest hash and 53 files in total.
This status covers package integrity. The builder does not run Emacs or
the Gnus service.

## Validation and exclusions

The builder validates PB-01 cue shape, WCSeat fixture IDs, Harbor SVG geometry,
the Conduit wasm digest against its tracked pin, both pinned Git source hashes,
and the Playwright package version against `package.json` and `package-lock.json`.
It checks the complete project through the public stage builder before adding
the local overlay.

Only the named generated artifacts, specified Conduit wasm, pinned game-source
files, synthetic HTTP-film source and inputs, and pinned Playwright and Gnus
packages are added. Symlinks, engine/browser binaries, other packages, caches,
logs, credentials, user data, real mail, transcripts, recordings, and
local-inputs are not copied. Existing generated partner dispatch output is
excluded. The staged source pins mention an optional local Conduit validation
route; all paths pinned by that route are included, so its provenance check can
resolve inside the stage.

Run the synthetic-tree tests with:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s native/release -p 'test_local_kit.py'
```

For an end-to-end headless seat check, run the staged
`native/bridge/workspace.test.cjs` with Node.js from the kit root. It exercises
the local PB-01 page, cue advance, pause/resume, stale-action rejection, frames,
and fixture selection using the installed system browser.

## macOS wrapper with an installed Godot app

`mac_kit.py` wraps the local kit with a user-supplied signed official Godot
4.5.1 app. It verifies the bundle identifier, Apple code signature team and
runtime `--version`, copies the app with macOS `ditto` metadata preservation,
and verifies the copied bundle again. It writes a double-clickable top-level
`Play.command`, `MAC-KIT-MANIFEST.json`, and `SHA256SUMS.txt`. The top-level
inventory includes file hashes and modes for the complete app runtime; the
original public and local manifests remain inside `native/` unchanged.

```sh
python3 native/release/mac_kit.py --repo . --revision <commit-or-ref> \
  --godot-app /path/to/Godot.app --out /path/to/new-mac-kit
python3 native/release/mac_kit.py --repo . --revision <commit-or-ref> \
  --godot-app /path/to/Godot.app --check
```

The wrapper only invokes the app with `--version`; any project smoke check
must use `--headless --audio-driver Dummy`. It does not install an account,
replacement engine, browser, or other dependency.

## Deterministic macOS archive

`mac_archive.py` creates a sorted ZIP from a complete, verified macOS kit.
It stores a fixed timestamp and Unix file modes, and checks every staged file
against `MAC-KIT-MANIFEST.json` and `SHA256SUMS.txt` before writing. The
archive verifier checks safe paths, entry ordering, hashes, sizes, executable
launchers, and the signed Godot bundle after extraction. The destination must
not already exist. Archive creation refuses a changed or expanded kit; verify
extracts only to a new directory and does not launch the app.

```sh
python3 native/release/mac_archive.py check-stage --stage out/mac-kit
python3 native/release/mac_archive.py create --stage out/mac-kit \
  --archive out/mac-kit.zip
python3 native/release/mac_archive.py verify --archive out/mac-kit.zip \
  --extract-to out/mac-kit-verified
```

The archive contains only the explicit kit inventory, including the installed
Godot runtime. ZIP bytes are deterministic for identical files and modes on
the same Python/zlib implementation; compression output can vary across
different zlib versions. No personal paths are crawled or added.
