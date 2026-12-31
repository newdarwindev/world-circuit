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
