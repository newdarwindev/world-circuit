# Stage B source and Stage E review

The active product reference is the verified sealed World Circuit RC5 / dev25 artifact `releases/D-RC5/World-Circuit.html`, SHA-256 `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`. The eight current `src/games/*/index.html` files match the whole-file pins in `stage-b-source-manifest.json`. G05's full dev20 HTML digest is `786b635fe208cbb9cbe0ff5b2a85aa8a7a53fdc2dd0dc4af49f795a334cc285c`. Its extracted reducer slice (`const rooms=[` to before `// All art is drawn`, 7,119 bytes) hashes to `3797d68efa6ab2ba657a30a7e1e04cde84d56588a18b68114f5a163371a376a7`; these are distinct whole-file and slice hashes. Ports resolve the packaged `src/games` tree and do not require `dist`.

## Source-derived transition coverage

| Slot | Pinned game source | Port surface | Material omissions |
| --- | --- | --- | --- |
| G01 | portal-arcade | Extracts Last Light parse/init/status/input/advance helpers. | The order is public in the game's status; six pattern families only. No broader prompt family. |
| G02 | zoo-shift | Extracts the Signal Jam closure; `shiftActive=false` is an explicit standalone-mode shim. | One fixed content seed/layout. Does not exercise the four-activity Full Shift. |
| G03 | game-mutation | Extracts Parcel Pinball game data and target/aim/move/act/arrive/tick/end helpers. | Fixed source seed and one target layout; only approved Parcel card rules are studied. |
| G04 | camera-tag | Extracts native round and 60 Hz tick helpers; loads the B snapshot's inline Shutters reducer and deadline policy. | Classic Runner vs CPU Owl comparisons cover two rooms. A separate full Shutters comparison tests Runner vs Director on the same two fixed room maps. Director duo, browser lifecycle, and external device paths are not evaluated. |
| G05 | world-anarchy | Extracts native fresh/openRoom/vote/action/step helpers. | Unassisted four-room course only; optional Quarry is excluded. |
| G06 | windowball | Calls `wcRules.initial` and `wcRules.step` directly; compares tracking script, legal random, and trained Q on side-rally vs CPU. | Four training venues and four disjoint held-out venues; no browser lifecycle or independent parent QA replay. |
| G07 | perspective-break | Extracts camera projection, role, route, step, and scoring helpers with a narrow deterministic DOM shim; compares route, random, and Q policies. | Only the source's two route variation bits; no browser lifecycle. |
| G08 | director-cut | Hand-transcribed ordinary Mimic transitions; checks LCG, public cues, timing bands, delayed response-deadline transition, and feedback. | Not an extracted reducer. Native Node VM state/text/control parity passed for 20 winning fixtures (820 steps) and three supplemental loss cases. This excludes browser/pixel/accessibility and real input timing; Beat Take and other Director modes are excluded. |

## Verification and result status

The bounded local Node suite passed 64 tests across all eight ports and the circuit harness. It covers frozen per-game source pins, deterministic native traces/state hashes, public observation boundaries, legal masks, terminals, G08 response deadline/feedback, and table aggregation. The tests run from the packaged `src/games` paths. This is local simulator evidence, not independent integration replay or browser qualification. The tests do not establish general 60 Hz performance.

Per-mode learned comparisons exist for G01–G08, with caveats and budgets in each report. The fixed Circuit harness drives all eight wrappers through random, scripted, and learned policies and reports native stop outcomes; it is not product acceptance or broad game generalization.

## Stage E policy comparisons

Fixed-budget Stage B Q studies now cover G04, G06, and G07. G04 trained three runs of three episodes on room 0 with a route-waypoint feature and 85% public route-script behavior during training; held-out room 1 Q cleared 0/12, versus script 8/8 and random 0/8. Those runs timed out at the native deadline. G07 trained five runs of 30 episodes with a 3,000-tick cap on seed 106; all 150 training runs were capped before terminal, so sample efficiency is null. On held-out seed 107, script cleared 50/50, random 0/50, and Q 0/50 (all Q failures were source terminal losses after timeout). G06 trained 100 episodes on four venues and evaluated on four disjoint venues: Q won 10/20 and drew 10; tracking script won 15/20 and drew 5; random lost 14 and drew 6. The Q and script Wilson intervals overlap, so the study does not show a clear learner advantage.

The common evaluation flow in `circuit/harness.js` drives all eight mode wrappers. It averages each learned Q row across all saved per-mode training runs, then freezes the resulting mode-specific ensemble. This fixes an audit finding: the earlier circuit loader silently selected only run zero from multi-run artifacts. In G01, that table failed every old circuit trial despite the per-mode table set clearing 20/25; the all-run ensemble wins all 8 fresh circuit G01 episodes and ties the scripted result on this same held-out family. Other audited runs still show low-budget failures: G03 ensemble fails all full-circuit episodes, G04 and G07 fail all focused learned trials, G05 has no win, while G02/G08 match their scripts and G06 remains 4/8 on the full route and 6/12 on the focused route. Those negative outcomes are retained, not masked by the G01 fix.

Earlier circuit outputs are preserved in the original `circuit/report.json` and CSVs. The separately named current fresh run is in `circuit/ensemble-fresh-report.json` and `circuit/circuit-ensemble-fresh-{evaluation,stage-evaluation,failures}.csv`. CSV quoting preserves typed native score objects in the aggregate; all 300 raw per-stop rows remain represented. Across eight fresh full routes, random completed 0/8 (mean 1.125 stops, first failure G02 all), scripted 2/8 (mean 7, first failure G05 in 6), and learned 0/8 (mean 3.5, first failure G03 all). In 12 fresh focused G04/G06/G07 routes, random completed 0/12, scripted 9/12 (three failures at G06), and learned 0/12 (all first failed at G04). Wilson bounds are broad. Fresh G01 prompts vary prompt text within the same held-out order family; this is not a new layout family.

An external G08 parity pass found the port ended a miss immediately and omitted the visible “Wanted …” feedback. The local adapter now exposes response feedback at input time, disables further move actions, and resolves success or loss only at the response-window deadline. Clock advancement is explicitly documented as a simulator transition, not player input. `tests/integration/mimic-parity/NOTES-v2.md` confirms exact inline-script Node VM parity for 20 fixture episodes and 820 steps, plus three separate wrong-action, late-correct, and no-response losses. The copied `g08-mimic/native-parity-report-v2.json` digest is `3c807a6f50b2bac4418c3505f2e9183323a3fc72f45f9e8ea9d15fbc53576de5`. The narrower check uses a stub DOM/RAF clock/WCBridge and does not qualify browser layout, pixels, accessibility tree, physical timing, compositor, or real keyboard dispatch. Older G08 tables stay unchanged.

Per-mode Wilson intervals and split caveats are reproducibly summarized by `node research/bots/confidence-report.js` into `mode-confidence.json`. Treat those intervals as uncertainty over the recorded trials, not proof of independent layout coverage. The circuit uses different learned tables and budgets per mode; it is not one transferable policy.

## Frozen source pin and packaging

The active directory resolves source files as `src/games/**`, so it works from Source.zip without access to `dist` or the private workspace. `stage-b-source-manifest.json` records the verified dev25 RC5 product hash and all eight per-game hashes. `GAME-ONLY-RESULTS.json` contains 27 game/variant-policy rows and six current circuit rows, embeds each raw evaluation row, and preserves per-game reward units. `STAGE-E-REPORT.md` is the compact per-policy outcome/reward/failure and training-efficiency summary. Verify source and active evidence pins with `node research/bots/check-active-evidence.js`; it is a stock Node check and excludes the archive. `PACKAGING.md` describes the paths, hashes, reproduction commands, and limits. The old dev13 files remain for audit/history.

Full Shutters results are kept separate from the earlier Classic table. On held-out room 1, the source-route script won 8/8 (Wilson 95% [.676, 1.000]); uniform legal random also had 8/8 native wins, but averaged 0.875 runner gates and 3 tags, showing those terminal wins are driven by the source's native outcome/score rules rather than completion of the five-gate goal. The trained table won 0/8 (Wilson 95% [0, .324]), reached one gate on average, and lost after three tags on every trial. It trained for six episodes on room 0 with 85% teacher actions; the results do not indicate learned improvement. Raw data and variant details are in `g04-camera-tag/shutters-report.json`, `shutters-evaluation.csv`, and `shutters-training.csv`.

For exact reproduction from the project root, use the current per-port pins and these stock Node commands:

```sh
node --test research/bots/g0*/port.test.js research/bots/g08-mimic/study.test.js research/bots/circuit/harness.test.js research/bots/common/metrics.test.js
node research/bots/g04-camera-tag/study-shutters.js
node research/bots/g08-mimic/study.js --fresh-parity
node research/bots/circuit/study.js --fresh-ensemble
node research/bots/confidence-report.js
```

`study-shutters.js` is separate from `g04-camera-tag/study.js`; the latter retains the Classic comparison. `circuit/study.js` evaluates the common all-eight full route and held-out G04/G06/G07 route, and records each failed stop plus Wilson intervals. Circuit tables are mode-specific, so its “learned” condition is an ensemble of distinct frozen tables, not one policy trained across the circuit. Adapters map native actions into explicit per-mode masks and fixed-step transitions; they do not reproduce camera, keyboard latency, browser rendering, multi-seat handling, host lifecycle, or 60 Hz scheduling.
