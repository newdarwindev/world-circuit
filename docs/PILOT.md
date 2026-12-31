# Native pilot · source checkpoint

31 December 2026 · Experimental continuation of the RC8 source tag

## Included in this snapshot

- `native/models` reads the actual eight game boards and builds an instrumented local player, `native/bridge/Studio.html`. Its board readers expose visible scene geometry. The original game HTML and rule hashes remain separately pinned.
- `native/project/arena`, `plinth` and `screenings` add native scenes, characters, cameras, presentation and recorded play to the shared studio. Screens use the game-owned rendering pipeline. The recordings are replays.
- `native/project/floor` contains the meeting set, prop, performance, stylus and session experiments. `native/partners` contains adapters and verification code for Stean, Meetings Lab, the camera compositor, Gnus, Roleplay Desk, offline English speech and a bounded Chromium-NX Wasm fixture.
- `native/experiments` contains the Blender CUDA example and a separate lower-body rig study. The lower-body study failed motion validation. Its generated meshes are intentionally absent from the playable cast.
- `src/studio` and `tests/studio` preserve earlier browser projection work. `research/bots/archive/dev13` contains historical game-state studies. `tools/packaging/rc8` records the release workshop and requires the original local kit and private production layout.

## Scope and test evidence

The RC8 source tag retains the tested desktop base. The new pilot is an integration checkpoint, with known unfinished tasks. It is not an RC9 qualification record.

| Check in the publication tree | Result |
| --- | --- |
| Browser rebuild | Integrated HTML matches the sealed game byte for byte |
| RC8 source gate | 319 of 319 tests passed with 29 scripts checked |
| RC8 and pilot Godot imports | Headless imports and composition script checks completed |
| Native browser pipe on Lion | Each revision observed Camera Tag and received at least 15 frames at 1200 × 720 |
| Pilot initial browser probe | Four of eight start pages expose a board immediately. Zoo Shift, Camera Tag, Perspective Break and Director’s Cut need further navigation before a board is present |
| End-to-end interview, workstation, shared camera and mail | Pending integration and new testing |
| 60 fps, human play and hand-held hardware | No new acceptance result |

The following commands exercise different boundaries. Import the native project and install the bridge dependencies as described in the main README first.

```sh
sh native/launch/Play.command --check-source
sh native/launch/Play.command --check-arcade
python3 -B native/models/build_stage.py
node native/models/observe.cjs out/observations
```

## Local dependencies

All adapters are source-level integrations. They do not come with an account, live mailbox, remote desktop, transcript database, microphone recording or production network access. Attach existing approved packages separately where needed. The standalone game remains playable without these packages.

| Partner | Expected input | Limit at this checkpoint |
| --- | --- | --- |
| Stean | Workstation demo #06, Paper Bay R3 and workshop catalog | Local export and player script only. Original player assets remain in the source product |
| Meetings Lab | Pinned storyboard and card fixtures | Game-only scenario directions and independent view specifications |
| Camera compositor | Original compositor Python modules and FFmpeg | Offline, two-stream CPU fixture |
| Gnus Fleet Workbench | Native Emacs and the approved 0.7.0-preview.2 package in the ignored vendor folder | Isolated mail test. Extended unread view is under repair |
| Roleplay Desk | Optional installed application practice library | Starter scenario only. Private interview history stays outside the checkout |
| Voice | Vosk and local small English model | Synthetic WAV tests only |
| Chromium-NX | Approved local Wasm module matched by digest | Fixed-size frame inspection. No OS guest or browser renderer |

Each partner directory documents its own input pins. The associated private production notes describe their original environment. Older measurements do not certify this combined source tree.
