# Silent smoke test for the extracted macOS kit

Use a trusted owner-local kit produced by the [macOS builder](LOCAL-KIT.md).
Run this from the repository root on macOS with Python 3.10+, Node.js 20+
and an existing Chrome or Chromium executable. The bridge needs the kit’s
pinned `playwright-core`. The test never downloads or installs dependencies.

If you have a ZIP, extract and verify it first. Choose a new extraction path.

```sh
python3 -B native/release/mac_archive.py verify --archive out/mac-kit.zip \
  --extract-to out/mac-kit-verified
```

For an existing extraction, start here. Set `--stage` to the directory containing
the top-level `Play.command`. Both executable arguments must be absolute paths.

```sh
python3 -B native/release/smoke_kit.py --stage out/mac-kit-verified \
  --node "$(command -v node)" \
  --chrome '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
```

The test copies the entire folder into a fresh temporary directory and checks
that copy’s hashes, modes, launchers and Godot signature before running it.
Allow room for one extra copy. The original extraction stays untouched. The
probe uses a temporary home, browser profiles, saves and logs, then removes
the temporary directory. It checks that Godot resolved its user data inside
that home. The staged bridges run headless Chromium with muted audio and
offline browser contexts. The test uses the bundled Godot executable with
`--headless --audio-driver Dummy` and requires disabled microphone input.

A successful run exits 0 and prints one JSON record with the revision, runtime
versions, observed frame counts and results. A failure exits 2. Each process
has a 60-second timeout. Older launchers without the expected silent options
and kits without browser support fail before the runtime checks.

## Evidence

- The top-level launcher runs `--verify-engine` and `--check-source`. The runtime
  must match the manifest and the stage script must compile without errors.
- An external Godot script instantiates the kit’s `floor/room.tscn` in QA mode.
  It checks that the fictional opening advances, both actor feeds update with
  geometry, and the seat delivers a synthetic offline PB-01 frame to Godot.
- The launcher’s `--check-arcade` must reach Camera Tag, deliver at least
  15 frames and report zero failed writes.
- The staged `workspace.test.cjs` exercises Paper Bay playback, cue advance,
  a changed frame, rejection of unavailable and stale actions, and fixture selection.

This checks scene startup and browser frame delivery. Visual quality, desktop
launch, audible output, microphone input and the visible map tour remain untested.
Use only trusted builds. The inventory checks integrity and the Godot signature
covers the engine. The kit also runs shell and JavaScript source.

Run the synthetic tests without Godot or a browser.

```sh
python3 -B -m unittest discover -s native/release -p 'test_smoke_kit.py'
```
