# Isolated Linux game runner

`run-linux-game.sh` reuses a Linux game bundle and an OCI image already on the
machine. It does not build the game, pull an image, install packages, create an
account, or start a service. The entire bundle is mounted read-only; only the
chosen output directory is writable. Networking is disabled, the root filesystem
is read-only, and CPU, memory, process count and runtime are bounded.

This is an OCI container runner, not a Linux virtual machine or a Wasm runtime.
The X11 mode displays the game's own window on the existing desktop. It does not
capture the desktop or produce a browser frame bridge. Use the game's documented
headless option with `--display headless` when it can render or emit frames
without a window.

## Run

On a Linux desktop with Docker or Podman and an existing image that contains the
game's runtime libraries:

```sh
native/partners/isolated/run-linux-game.sh \
  --bundle /path/to/game-bundle \
  --entry bin/game \
  --image existing-linux-runtime:tag \
  --display x11 -- --safe-game-option
```

To display the existing web game with a Linux Chromium executable already in
the same bundle, place `World-Circuit.html` and its local resources alongside
the executable and pass:

```sh
native/partners/isolated/run-linux-game.sh \
  --bundle /path/to/browser-game-bundle --entry usr/bin/chromium \
  --image existing-browser-runtime:tag --display x11 -- \
  --app=file:///game/World-Circuit.html --user-data-dir=/tmp/wc-profile --no-first-run
```

That is direct browser interaction with a local file. It does not use the
project's Node/Playwright frame protocol.

Keep the game bundle at a path readable by the current account. `--entry` is a
relative executable path inside that bundle. `--output` selects the writable
directory mounted at `/output`; by default the runner uses `BUNDLE/out`. Game
arguments follow `--`. The default display uses the current `DISPLAY`, the
existing `/tmp/.X11-unix` socket, and the current `XAUTHORITY` file when set.
The runner makes no display-server access-control changes. `--display headless`
omits display mounts; pass the game's documented headless-rendering options
after `--`.

The selected image must already exist locally. It must contain the libraries
needed by the game and a compatible `/bin/sh` is not required because the game
executable is invoked directly. The runner does not provide a virtual GPU or
translate Windows/macOS game binaries.

## Local checks

```sh
native/partners/isolated/test-runner.sh
```

The test uses a temporary fake OCI command to inspect the assembled arguments;
it does not start a container, game, or desktop viewer. For a real display run,
the game and image need to be supplied by the owner of the target machine.

## Lion to Strix public handoff rehearsal

`rehearsal.py` stages a controlled, minimal Godot project containing only the
public relay code, its meeting fixture, the two existing QA cases, the replay
QA and the five exact observer packets. It runs the two existing cases and
feeds each real packet to `PublicRelay.receive`, checking serial, event count,
end frame, scene, owner, score and handover count against fixed public
expectations. The proof contains input hashes, check counts, status and runtime
constraint flags; it omits machine and account paths.

On Lion, validate the game scripts with the supplied macOS Godot executable.
This does not call an OCI runtime:

```sh
export GODOT_BIN=/path/to/supplied/macos-godot
python3 native/partners/isolated/rehearsal.py \
  --prepare-only \
  --godot "$GODOT_BIN"
```

On a Linux host, pass the supplied Linux Godot executable and the already-present
isolated runner. The command runs headless with dummy audio in `ubuntu:24.04`,
without networking, a visible window, or desktop capture:

```sh
export ISOLATED_DIR=/path/to/world-circuit/native/partners/isolated
export WORLD_CIRCUIT_ROOT=/path/to/world-circuit
export GODOT_BIN=/path/to/supplied/linux-godot
python3 "$ISOLATED_DIR/rehearsal.py" \
  --run-container \
  --source-root "$WORLD_CIRCUIT_ROOT" \
  --godot "$GODOT_BIN" \
  --runner "$ISOLATED_DIR/run-linux-game.sh" \
  --proof-out /tmp/public-handoff-rehearsal.json
```

The container run must exit successfully and report all 29 duel checks, all 32
shift checks, and five accepted, outcome-matched packets. If the supplied Godot
binary cannot start because `libfontconfig.so.1` is absent from the existing
Ubuntu image, the verifier reports that exact runtime warning and exits as
blocked. When Godot starts and returns the expected full result, a font discovery warning remains visible in the evidence. The verifier checks exit status, script errors, all packet outcomes and exact check counts. On Lion,
run `python3 -m unittest native.partners.isolated.test_rehearsal` for the
packaging and proof-format checks.
