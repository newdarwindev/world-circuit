# World Circuit Studio · RC8

**31 December 2026 · Stage F · Private desktop candidate · Public release blocked**

Extract the entire kit. Open PLAYTEST.html for the illustrated controls and gallery. Start Play.command on macOS or `./Play.sh` on Linux x86-64. Studio scenes use the bundled Godot 4.5.1 Forward+ engine. Live rounds need a local Chrome or Chromium and Node.js 20+. Tests ran on Apple silicon and a Linux Vulkan desktop. For a continuous tour, add `--reel --circuit --artist owl` to the launcher command.

## What is playable

The map contains eight animated 3D miniatures. Select Play to run the original RC6 arcade in a private browser child. Studio renders the 1200 × 720 game surface and sends bounded local commands over pipes. The eight game simulations, art and game controls still live in the archived web product. Standalone and Studio saves use separate stores. The original browser product and its game-only training lab are preserved. The Stage E test and learning records are historical.

In the room, press P for an alternate performance, F2 for a 360° view, V for a two-guest Fieldnote call or F9 for Studio Mix. F10 promotes a source. F4 changes the secondary camera between the room, a portrait where available and a panorama. F5 switches the recorded preview while idle. Return to the live game to resume. The desktop, projected screen and companion view share the transport. The fictional browser, camera views and films use bundled or game-rendered material. They do not ingest the real desktop. A preview cannot award progress.

## Character and screen work

Fifteen animated Blender performers share the eight-second take, gaze, facial control, room lighting and alternate detail levels. Twelve have a second portrait performance guided by the approved Strix material. Owl and Frog have dedicated alternate meshes. The coats, paws and wings, gesture cues, eye movement, portrait lenses and scenic windows have been revised. Each room has a miniature view beyond the window in full and reduced detail. The separate Blender workshop contains 17 editable scenes. Each was reopened and rendered. Their imported triangle counts match the source meshes.

The 15 Studio R1 composition frames are preserved. Associated silent films are playback transcodes. Beetle, Otter and Leopard have R1 material only. Source portrait sheets stay in the authorized owner review folder. No likeness, reverse silhouette, photorealism, 3% tolerance or redistribution sign-off has been inferred from render tests.

The RC7 Tiger screening had a dark laptop throughout. Retain that clip only as failure evidence. A forced blackout also defeated an early RC8 recovery path. The final build distinguishes a missing surface binding from a dark camera feed, replaces the failed source when needed and stops after two attempts. The precise historical trigger remains unresolved. The new room and portrait screenings were captured again from this revision and verified separately.

## Verification and rollback

- Manifest.json records the Git revision and source archive. CHANGES.csv compares against RC7. Runtime.json records the playable tree. Run `python3 verify.py` from the extracted directory. See TESTS.csv and Evidence/Native-runs.csv for the actual scope of each result.
- The frozen project SHA-256 is `ad11fd66a254e02ec5d31a791dc8ae64d5422a6a345ca35f54dfce7973aec705`. The project and bridge inventory digest is `080684491ab36c6399910ed2342e2b24f934c0ee5d2411bd1632cfc113bcf2f4`. Evidence/Payload.sha256 records the two desktop snapshots.
- RC7 remains available at `ab8c04150ee3138027b893215d0c68afb3a4c7ee`. Its archive SHA-256 is `37fd0a255695a05485c7d6a1c57386ff6cbb2b992023a179d8c37005affd6aaa`. Extract it separately to roll back. The RC6 arcade itself is `2ae6892bea4ac0abc77b43d92eb7591fa6559dc1`. Do not replace any earlier save or approved reference.
- Lion passed 12 headless, 13 rendered and 10 interactive groups. Strix ran nine selected groups including 229 checks and 12 rendered portraits. The live Strix game smoke test counted 15 frames in 973 ms including startup. The Blender MCP exchange proof covers the previously validated local authoring tools. MCP is optional and is not required at runtime.
- Forced screen failure tests passed on both renderers and in three additional Lion probes. Studio Mix was checked at two sizes per renderer. A Portal Arcade win persisted one badge across a fresh child. Windowball tracked a natural 0–5 loss. Journal and live browser cases appear separately. Scripted observations establish behavior for those cases only.
- The guide uses 42 gallery combinations, tested at desktop and compact browser dimensions. The screenings contain 15 room takes and 12 portraits at 1920 × 1080, 192 frames each. Fixed-step screening playback is independent of interactive timing.

## Frame pacing

Each host ran five 120-second workloads following 10 seconds of warmup per case at 1920 × 1080. Percentiles use nearest rank in milliseconds. The target is 16.667 ms on **every** interval. Both hosts failed it in every scene. Counts of missed refresh slots are estimates. See Evidence/Timing/frames.csv for draw, geometry and memory measures and a separate historical RC7 run.

| Host | Scene | Samples | p50 | p95 | p99 | Over 16.667 | Over 33.333 | Estimated missed slots |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Lion | browser-room | 7196 | 16.684 | 18.497 | 20.748 | 3691 | 1 | 1 |
| Lion | camera-two | 7197 | 16.666 | 19.431 | 21.249 | 3593 | 0 | 0 |
| Lion | movie | 7196 | 16.707 | 18.038 | 18.797 | 3725 | 0 | 0 |
| Lion | studio-mix | 7197 | 16.685 | 17.530 | 18.241 | 3696 | 0 | 0 |
| Lion | portrait | 7197 | 16.650 | 17.804 | 19.272 | 3456 | 0 | 0 |
| Strix | browser-room | 7137 | 16.588 | 21.541 | 40.986 | 3320 | 138 | 168 |
| Strix | camera-two | 7138 | 16.632 | 22.661 | 42.744 | 3397 | 141 | 163 |
| Strix | movie | 7141 | 16.594 | 20.555 | 41.011 | 3366 | 134 | 162 |
| Strix | studio-mix | 7102 | 16.558 | 21.105 | 43.225 | 3338 | 149 | 182 |
| Strix | portrait | 7140 | 16.646 | 21.219 | 38.664 | 3486 | 118 | 133 |

No usable GPU timestamp series was returned. These frame intervals include rendering, scheduling and presentation. They cannot establish a single cause for a long frame. Prioritize profiling Strix presentation stalls and source updates, then repeat the same workloads and thresholds.

## Remaining acceptance

The next engineering pass is live relief rendering of the game boards with shared state and reversible projected input. Preserve the classic surface when the layout or an interaction cannot be reproduced faithfully. Seek separate owner review of the new character performances. Human balance, two human players, two physical controllers, mobile device behavior, native mobile builds, live scale and other platform combinations are unverified. The phone seen in Studio is virtual. No deployment or publication is authorized by these results.
