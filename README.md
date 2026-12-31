# World Circuit

A playable offline circuit of eight games with a native Godot studio, a Blender-built cast, projected game surfaces and a game-only learning lab.

**Current tree** · [Native pilot and integration checkpoint](docs/PILOT.md). For the frozen desktop source use the `rc8-source` tag. Both revisions preserve the same browser game.

![A room in the Godot studio](native/handoff/Images/cover.jpg)

## Play the browser build

Open [Release/World-Circuit.html](Release/World-Circuit.html) in a local browser after cloning. No service or build step is required. The eight standalone editions are under [Release/Games](Release/Games), with the historical rollback beside the game. [Circuit Lab](Release/Circuit-Lab.html) plays back offline simulation results. The [playtest guide](Release/PLAYTEST.html) describes the controls.

## Run the studio from source

Use Godot 4.5.1, Node.js 20+ and a local Chrome or Chromium installation. The browser bridge uses a pinned Playwright Core package. Install that package once, or supply it from an existing offline cache.

```sh
npm ci --prefix native/bridge --ignore-scripts --no-audit --no-fund
export GODOT_BIN="$(command -v godot)"
"$GODOT_BIN" --headless --path native/project --import
sh native/launch/Play.command --circuit
```

Set `GODOT_BIN` to the actual executable if it is outside your path. Use the main room, character views or circuit map for the playable 3D scenes. F6 goes to the map. F9 and F10 open and cycle the multi-view mixer. The optional historical Cinema and plate views use separate reference inputs. See [Source and materials](docs/SOURCE.md).

## Reproduce the game and tests

The sealed desktop RC8 uses the Stage E browser rules. Stage F added presentation and qualification. Use Python 3.9+, a current Node with the test runner, and fresh output paths.

```sh
python3 -B tools/build.py --stage E --standalone --freeze --out out/rebuilt
python3 -B tools/source_gate.py out/rebuilt
cmp out/rebuilt/World-Circuit.html Release/World-Circuit.html
```

The [original build notes](docs/RC8-BUILD.md) describe optional browser, research and qualification tests. Additional suites require Python Playwright, Chromium and Pillow. For Blender authoring, see [the asset guide](native/ART.md).

## Which evidence applies

The public baseline derives from desktop RC8 dated 31 December 2026, original revision `6ec8af02e577531b366bf9adae99d5c40380f906`. See the [measured results](native/handoff/NOTES.md). Both desktops missed the strict 16.667 ms requirement. The source checks here do not establish a human co-op, physical device or scale result. Rebuilt artifacts, private archive receipts and source snapshots have different identities.

[Source notice and component licenses](NOTICE.md)
