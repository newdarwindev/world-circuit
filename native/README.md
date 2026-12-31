# World Circuit Studio · RC8

Private desktop release for macOS (universal) and x86-64 Linux. The release root contains `Play.command` and `Play.sh`. Begin at the circuit map, select one of the eight miniature worlds and press Play. Select Visit studio to meet the cast. For a continuous, score-free screening run `./Play.command --reel --circuit --artist bear` on macOS or use `./Play.sh` with the same arguments on Linux. Mouse or keyboard interaction can stop the tour.

### Controls

| From the studio | Try this |
|---|---|
| F6 | Select a miniature. Rotate it, watch the recorded clip and choose Play for a live round. |
| Left / Right, C, Space | Change artist, cycle the room cameras, pause the take. Brackets step the animation at 24 frames per second. |
| F3 | Inspect the character. Use A and D to turn, Up and Down for framing, S for continuous spin, Home to reset. |
| P | View the alternate portrait on the 12 supported performers. Owl and Frog have separate alternate meshes. Click to greet the artist. |
| F2 | Look around the empty room. Drag or use the arrows. Use + and − to adjust the lens. Home recentres. |
| V | Meet animated guests on the fictional Fieldnote page. The two video tiles have separate worlds. |
| F9 / F10 | Open Studio Mix, then cycle the large panel. Click an inset to promote its source. |
| F4 / F5 in Studio Mix | Choose Camera 2, Portrait where available or Panorama. Toggle between a gameplay preview and the recorded studio film. The projected toolbar works on the desk and phone. The film switch is disabled during a live game. |
| F7 / F8 | Use the companion view, or switch between the device and the room. |
| R / F / D / E | Room, Cinema, Director and cut editor. |
| H / F1 | Hide the controls, or read the help card. |

Use the on-screen controls on keyboards with system function keys. During a game, ordinary gameplay input is routed to the game. Use the studio controls to leave it before changing performers. Launch `--artist owl --portrait --portrait-hd` for a portrait, `--artist fox --view gallery` for a pose review, `--artist cat --scout` for an environment or `--lite --circuit` for reduced detail. A panorama rotates from a fixed origin. Room and Character stage use live geometry.

### Software

The kit carries Godot 4.5.1 and Playwright Core 1.66.1. The production scene uses Forward+, Metal on the tested Mac and Vulkan on the tested Linux machine. Use an existing Node.js 20+ installation and a compatible local Chrome or Chromium for live games. The bridge can use `WC_NODE` and `CHROMIUM` to select existing executables. The launchers do no installation. The map, films, character rigs, portrait effects, in-world browser, cameras, visit room and cut editor can run without a browser process. `bridge/World-Circuit.html` opens the complete legacy game separately when the desktop graphics path is unavailable.

### How it works

`project/app/stage.gd` is the composition root. A selected character and room load from glTF into the main world. The motion layer poses a skinned character, applies the chosen performance, gaze and expression, and solves contact on selected paws. With a game active, an observation of the game influences gaze and the result drives a reaction. The circuit loads an independent miniature in its own viewport.

The devices are actual 3D surfaces. A ray hit maps to the visible texture through the bezel, aspect-fit bounds and monitor layout. The local Fieldnote browser displays authored fictional content. Each visiting guest is a separately animated 3D scene. The second camera excludes the screen geometry. The Studio switcher composes three sources and maps input to the correct one, suspending an active round when switching away. Cinema replaces the room with the supplied performance film and projects content through its tracked quadrilateral and masks. A recorded preview cannot award progress.

The eight rule modules, their art and their saves remain the RC6 browser product. The native game surface verifies the SHA-256 of that single file, then starts a local child for play. The child loads only the bundled game, reports bounded state and transports 1200 × 720 images over local pipes. There is no system display, remote browser, microphone, physical camera or network stream. Screen presentation rate and browser transport rate are different measurements. See `bridge/README.md` for protocol details.

The desktop saves the approved game keys under Godot's application data directory `AniAgents/WorldCircuitStudio`. Automated runs use a test subdirectory. A reset conflict asks you to reopen the game. No personal browser profile is read. Playing the plain HTML in your normal browser uses that browser's own separate store.

### Rebuild and inspect

Use Python 3.9+ and Node.js 20+. Extract the complete private release and extract `Source.zip` separately. Run these commands from the extracted source root. Use new destinations.

```sh
export KIT=/absolute/path/to/World-Circuit-RC8
python3 -B "$KIT/verify.py"
python3 -B native/tools/assemble.py --reuse "$KIT" --out ../desktop-rebuild
python3 -B native/tools/check_assets.py
python3 -B native/tools/check_regalia.py --out ../regalia.json
python3 -B native/tools/lenses/check.py
```

The full verifier checks the archive, preserved references, bridge, meshes and projections, reproduces RC6, executes its source tests and reassembles the playable tree offline. The assembly reuses the verified engine binaries and pinned dependency from the kit. It requires no Blender render or stock media download. See `ART.md` for changing artwork, `director/README.md` for the optional local Blender MCP and `docs/CREDITS.md` for private-use provenance.

### Exercise the actual engine

Use the application executable at `$KIT/Engine/Godot.app/Contents/MacOS/Godot` on macOS or `$KIT/Engine/godot` on Linux. Set `GODOT_BIN` to that absolute path. In the following commands the tests operate on an assembled tree with its adjacent bridge dependencies. For rendered checks, leave a graphical desktop open and avoid interacting with the test window.

```sh
python3 -B native/tools/qualify.py --engine "$GODOT_BIN" --project "$KIT/project" --group headless --out ../checks-headless
python3 -B native/tools/qualify.py --engine "$GODOT_BIN" --project "$KIT/project" --group render --out ../checks-render
python3 -B native/tools/qualify.py --engine "$GODOT_BIN" --project "$KIT/project" --group rounds --out ../checks-rounds
python3 -B native/tools/qualify.py --engine "$GODOT_BIN" --project "$KIT/project" --group timing --out ../checks-timing
python3 -B native/tests/frame_times/analyze.py ../checks-timing/timing
```

The runner checks exit status, report contents, completion markers and engine errors. An optional `--jobs visits,guests` selects part of the rounds group. The five timing workloads take about 11 minutes plus setup. A completed measurement provides samples for evaluating the 16.667 ms threshold. It does not itself qualify performance. See the release test register for actual outcomes and exclusions.
