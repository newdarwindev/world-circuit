# Stage B source review

Pinned input: the eight per-game HTML files under `dist/dev13/source/src/games/*/index.html`, carried by integrated product digest `8ee1225306ce251cae398031ad1073d051692bc4fa38cf68c0ba20b991350e44`. `stage-b-source-manifest.json` records the eight individual file hashes used by each local port. The tests resolve only this snapshot.

## Source-derived transition coverage

| Slot | Pinned game source | Port surface | Material omissions |
| --- | --- | --- | --- |
| G01 | portal-arcade | Extracts Last Light parse/init/status/input/advance helpers. | The order is public in the game's status; six pattern families only. No broader prompt family. |
| G02 | zoo-shift | Extracts the Signal Jam closure; `shiftActive=false` is an explicit standalone-mode shim. | One fixed content seed/layout. Does not exercise the four-activity Full Shift. |
| G03 | game-mutation | Extracts Parcel Pinball game data and target/aim/move/act/arrive/tick/end helpers. | Fixed source seed and one target layout; only approved Parcel card rules are studied. |
| G04 | camera-tag | Extracts native round and 60 Hz tick helpers; loads the B snapshot's inline Shutters reducer and deadline policy. | Evaluated policy uses Classic Runner vs CPU Owl on two rooms. Shutters, Director, duo, browser lifecycle, and external device paths are not evaluated. |
| G05 | world-anarchy | Extracts native fresh/openRoom/vote/action/step helpers. | Unassisted four-room course only; optional Quarry is excluded. |
| G06 | windowball | Calls `wcRules.initial` and `wcRules.step` directly. | No bot policy comparison or trained learner; no browser lifecycle or independent parent QA replay. |
| G07 | perspective-break | Extracts camera projection, role, route, step, and scoring helpers with a narrow deterministic DOM shim. | Only the source's two route variation bits. No learned policy; no browser lifecycle. |
| G08 | director-cut | Hand-transcribed ordinary Mimic transitions; validates the frozen B file and compares the copied LCG with source `seededRandom`. | Not an extracted reducer. Independent transition parity is still required; beat-take and other Director modes are excluded. |

## Verification and result status

The bounded local command passed 43 tests across all eight ports. It covers source pins, deterministic native traces/state hashes, visible observation boundaries, legal action masks, and terminal behavior. This is local simulator evidence, not independent integration replay or browser qualification. The tests do not establish general 60 Hz performance.

Study scripts were rerun against the B source pins where a study exists. The measured comparisons remain small and game-specific. G01 and G02 learners tie their visible-information scripts; G03's learner fails the held-out authored rule card; G05's learner does not beat its scripted baseline. G08's learner ties its script on its deterministic held-out seeds. G04 and G07 have scripted/random baselines only. G06 has no policy comparison. These data do not support one aggregate circuit score or broad game generalization.

A circuit-level claim is gated on a circuit runner that uses one normalized adapter contract (`reset(seed)`, `observe()`, `step(publicAction)`, `result()`), a declared order and per-game policy for all eight slots, training/evaluation splits fixed before runs, and one held-out end-to-end score with per-slot failure attribution. No such circuit runner or aggregate result is claimed here.

## Stage E policy comparisons

Fixed-budget Stage B Q studies now cover G04, G06, and G07. G04 trained three runs of three episodes on room 0 with a route-waypoint feature and 85% public route-script behavior during training; held-out room 1 Q cleared 0/12, versus script 8/8 and random 0/8. Those runs timed out at the native deadline. G07 trained five runs of 30 episodes with a 3,000-tick cap on seed 106; all 150 training runs were capped before terminal, so sample efficiency is null. On held-out seed 107, script cleared 50/50, random 0/50, and Q 0/50 (all Q failures were source terminal losses after timeout). G06 trained 100 episodes on four venues and evaluated on four disjoint venues: Q won 10/20 and drew 10; tracking script won 15/20 and drew 5; random lost 14 and drew 6. The Q and script Wilson intervals overlap, so the study does not show a clear learner advantage.

The common contract in `circuit/harness.js` now drives all eight mode wrappers. `circuit/study.js` evaluated eight-stop and fixed held-out three-stop routes with paired independent circuit/policy seeds. The full eight-stop route completed 2/8 for the scripts, 0/8 for learned tables, and 0/8 for random controls. Script first failed at G05 in six trials; learned first failed at G01 in all eight; random first failed at G02 in all eight. The focused G04/G06/G07 route completed 9/12 for scripts and 0/12 for both learned and random; scripted failures stopped at G06. Circuit Wilson intervals are wide at these budgets. `circuit-evaluation.csv`, `circuit-stage-evaluation.csv`, `circuit-failures.csv`, and `circuit/report.json` retain all trial outcomes and per-stop failure attribution.

Per-mode Wilson intervals and split caveats are reproducibly summarized by `node research/bots/confidence-report.js` into `mode-confidence.json`. Treat those intervals as uncertainty over the recorded trials, not proof of independent layout coverage. The circuit uses different learned tables and budgets per mode; it is not one transferable policy.
