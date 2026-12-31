# World Circuit · RC5

**Private Stage D candidate · 30 December 2026 UTC**

Open [World Circuit](World-Circuit.html) from disk. The [illustrated guide](PLAYTEST.html) links all eight independent practice files. Keep this copy at the same location to retain its browser save. A session-only warning means progress may disappear on reload. No server or download is needed to play.

## What changed since RC1

The eight venues now share a map, progress journal, input options and replay history. Each venue opens a different Windowball court. The cabinet block can change play in Canopy. A tour asks one or two local seats to choose three different stops. Completing them earns a selectable ball trail. The eight-badge frame is a separate reward. The optional cast view shows original characters and room models, including split views. A lightweight 2D renderer covers unavailable WebGL. Some games supply progress or pose data only, so the companion view cannot always mirror exact player positions.

## Full circuit

An automated player started with a clean, offline Chrome profile, used actual buttons and keys, then checked the terminal scores against the game UI and the hub journal. Eight unique runs and eight badges survived reload with the frame. All eight movies matched without changing progression. The driver used both seats and aimed the opposing camera away. These results cannot establish human difficulty or co-op usability. The clear route covers one path per game.

| Game | Played path | Score | Replay checkpoints matched |
| --- | --- | ---: | ---: |
| Portal Arcade | Frogfall | 1 | 2 |
| Zoo Shift | Hot Potato Pipeline | 1875 | 6 |
| Game Mutation | Lantern Relay | 5 | 5 |
| Camera Tag | Classic Chase | 10–0 | 20 |
| Floor Is Lava — World Anarchy | Quarry challenge | 800 | 4 |
| Windowball | Classic two-player | 5–4 | 8 |
| Perspective Break | Five rooms, 13 bridges | 3275 | 4 |
| Director's Cut | Timed six-cue take | 420 | 4 |

### Other checks on this exact build

- All eight doors opened and returned at 1350 × 940 and emulated 360 × 740. All eight map stops launched the matching court. Browsing earned no rewards. Independent file smoke test **PASS**.
- Pointer and focus review passed 16 observations and a coverage check. Four extra unfitted surfaces are diagnostic controls. Pointer play finished a match and its saved replay matched. Controller separation and loss used synthetic local slots.
- The three-stop tour recovered an interrupted round. After reload, its award persisted once. A 5–4 Classic recording kept the trail after deselection. A reset in a second tab cleared it.
- Concurrent and deliberately delayed two-tab tests each kept two games, one badge and two playable movies after reload. Storage recovery **PASS**. Race and reset fixture **PASS**. See the reports for any synthetic message steps.
- Table ballots resolved a two-seat tie and a no-vote round. Five changed rounds cleared and replayed.
- The gallery drew all eight rooms with WebGL 1 and separately with WebGL disabled at a compact viewport. WebGL previews reported 2,356–8,864 triangles and one draw call per frame. These are measured scene counters on this browser.
- The first tour probe hit browser policy during observation. The first two replay probes used the wrong journal field and installed a delayed-event fixture too late. Corrected drivers passed against the same game bytes. The independent checker initially expected the saved boolean in a replay result. The v1 contract uses the assist enum there. Regression tests now reject conflicting flags and enum values even under a valid record digest. The earlier reset race had a production fix before this freeze. See [TESTS.csv](TESTS.csv) for retained failures, simulations and historical runs.

## Frame timing

**Strict 16.667 ms target missed.** Offline Chrome 159.0.8154.113 at 1280 × 720 ran Quiet Circuit practice for 30 seconds per view with the same 60 observed actions each time. Values in milliseconds are rounded here to three decimals. Comparisons use original samples. The base view hides the companion.

| View | Context | p50 | p95 | p99 | Over target | Estimated drops |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| base | hub | 16.700 | 16.800 | 16.800 | 1108 / 1800 | 0 |
| base | game | 16.700 | 16.705 | 16.800 | 1111 / 1800 | 0 |
| far | hub | 16.700 | 16.700 | 16.800 | 1123 / 1800 | 0 |
| far | game | 16.700 | 16.700 | 16.800 | 1129 / 1800 | 0 |
| mid | hub | 16.700 | 16.700 | 16.800 | 1113 / 1799 | 0 |
| mid | game | 16.700 | 16.700 | 16.800 | 1126 / 1800 | 0 |

No long tasks or long animation frames were observed in these samples. No specific stall cause was established. Frame callbacks do not measure scanout. Far and mid detail used 3,060 and 8,188 triangles, one draw call each, with estimated geometry footprints of 1,473,984 and 3,940,080 bytes. Peak device memory and physical GPU performance are unknown. [Raw timing](Evidence/timing/live_timing.json) includes action timing and file hashes.

## Reproduce and roll back

Run `python3 -B verify.py` here with Python and Node installed. The verifier checks the manifest, extracts [Source.zip](Source.zip) in a temporary directory and reproduces ten outputs including the hub, eight game files and build metadata. The source gate parsed 29 scripts and passed 242 tests with Python 3.9.6 and Node 26.13.0. The source README includes the browser commands. The original R1, C1 and RC1 bytes are preserved in the archive. [Rollback.html](Rollback.html) is RC1. Opening it does not undo browser storage changes.

- Candidate SHA-256 `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`
- [Artifact list](Manifest.json) · [Source changes from the RC1 seed](CHANGES.csv) · [All 18 packages](WORK-REGISTER.csv)
- The browser reports identify input routes, exact digests and test limits. Historical development snapshots retain their original paths and are outside this release. The original 599-entry kit remains separate.

## Remaining acceptance

Human co-op, physical mobile and gamepad testing, alternative browsers, assistive technology and sustained performance remain open. Repeat the complete Zoo shift, the four-room Lava route under scheduling jitter, every alternate subgame and the remaining Portal guest side rally on this revision. Compact controls and focus affordances need human review. Stage E research and Stage F extended acceptance are deferred. There is no external distribution or deployment approval in this package.
