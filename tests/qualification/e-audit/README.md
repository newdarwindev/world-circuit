# Stage E independent audit

`check.py` is a Python 3 standard-library check for the fresh full-circuit and focused three-stop artifacts. Run it from any working directory with:

```sh
python3 -B tests/qualification/e-audit/check.py --json
python3 -B tests/qualification/e-audit/check.py --self-test
```

It verifies report-pinned artifact sizes and SHA-256 values, raw row counts and uniqueness, failure-row retention, route/policy summaries recomputed from circuit CSVs, and reconciliation of each circuit to every native stage result. The negative probes inject invalid boolean encoding, remove a failed row, and flip a stage outcome; each must be detected. It does not call Node, browsers, networks, or game controls.

## Code review observations

The ports expose immutable observations and per-mode action masks. `step` checks the mask before advancing. Stage caps and rejected actions are failures (the harness throws on rejected actions). The G06 object control mask is expanded into controls in the circuit harness. Rewards remain native per stop; circuit normalized reward is the count of native wins divided by scheduled stops, and complete requires all stops to return a native win. The learned circuit condition is mode-specific: `harness.js` averages each saved table row across all runs for that mode, installs it in a zero-epsilon policy, and stops exploration. It is not one cross-game learner.

Policy-visible information and split constraints found in the port/study code:

- G01 deliberately reveals the full answer and the next lamp. Four of six order families train, one is development, one is held out; prompt variants in that one family are not new layouts. Even uniform legal actions cleared all 25 evaluation trials, consistent with the unusually permissive one-input-per-frame retry opportunity.
- G02 exposes code in transmitter view and the shuffled room legend in receiver view; remembered prior observations are policy state. All resets use content seed 104, so train and evaluation rows repeat one content family. Script and Q both cleared 25/25.
- G03 exposes hint, rules, aim, score and flight status. Seed 1729 is fixed and the held-out P03 is an authored rule card, not a new layout. Q cleared 0/25 while the visible-hint script cleared 25/25.
- G04 uses a public native route-waypoint feature, with public scripted actions supplying 85% of training actions. Three runs of three 6000-frame episodes train on room 0 and evaluate on room 1. Q cleared 0/12; script 8/8; random 0/8. Only two authored rooms exist.
- G05 exposes position, current platforms, ballot options and totals, while withholding the future ballot draw. Five runs train on seeds 12–16; evaluation uses disjoint seeds 18–22. Q cleared 0/25 and the edge-jump script 5/25.
- G06 passes native public ball, paddle, venue and score state with a legal control mask; seat 1 is the fixed CPU. Training venues and four evaluation venue IDs are disjoint. On the 20 held-out one-point side-rallies, Q won 10/drew 10, script won 15/drew 5. Intervals overlap; this is limited evidence.
- G07 exposes public camera/target geometry, role and bridge state. Five runs train 30 episodes each on seed 106; all 150 train episodes hit the 3000-tick cap before terminal. Held-out seed 107 yielded Q 0/50 and route script 50/50. The two seeds span only the source's two route bits.
- G08's pattern is private in the adapter and omitted from policy observations; cues arrive during public demonstration and are hidden during recall. The study partitions the 120 exact patterns into 72 train, 24 development and 24 test patterns. Five runs of 400 train episodes each; Q and the memory script cleared all 120 held-out rows, random cleared none. This is 24 distinct held-out permutations, not broad timing or layout evidence. Ordinary Mimic is hand-transcribed; its stated native Node VM check covers recorded transitions, not browser rendering or real input.

## Circuit results (baseline artifacts)

The initial fresh report had 8 full routes and 12 focused three-stop routes per policy, with the same circuit seeds paired across policies. Raw CSV arithmetic independently matched the report:

| Route | Random | Scripted | Learned ensemble |
| --- | ---: | ---: | ---: |
| Full 8 stops | 0/8 complete; 1.125 mean stops | 2/8; 7.0 mean stops | 0/8; 3.5 mean stops |
| Focused G04/G06/G07 | 0/12; 0 mean stops | 9/12; 2.75 mean stops | 0/12; 0.5 mean stops |

The main failure bottleneck for learned was G03 in full routes (8/8 first failures) and G04 in focused routes (12/12). Scripted full routes first failed at G05 (6/8); focused routes first failed at G06 (3/12). There are only 8 and 12 repetitions, and repeated seeds do not create independent map families. The focused route is selected, not a random set of three games. These are source-derived synthetic runs, not product, browser, input-device, or 60 Hz qualification.

The first audit run found two evidence-integrity defects: terminal `score` objects became `[object Object]` in the CSV, and `failureAnalysis.files` referenced unsuffixed older filenames. The lead regenerated the evidence with typed JSON score values and corrected paths. Current `audit.json` reports 60 circuit rows, 300 stage rows, 49 failed circuit rows, zero reconciliation errors and zero findings. All 300 score values parse as JSON with outcomes matching their stage rows. The 24 G08 replay digests changed with the corrected port v2; aggregate outcomes and other recorded fields remained unchanged per the lead's regeneration comparison. The check independently verifies current score typing, report/artifact pins and current per-mode source pins.

The packaged `src/games/*/index.html` hashes match all eight Stage B manifest source pins. That establishes adapter source alignment at the game-file level; the report still names its Stage B product snapshot, and this audit does not establish parity of the assembled RC5 host shell, browser lifecycle, or physical inputs.

## New paired eight-route panorama

Use the independent CPU-only check for the `research/qualification/circuit/` bundle:

```sh
python3 -B tests/qualification/e-audit/paired.py
python3 -B tests/qualification/e-audit/paired.py --self-test
```

`paired.py` checks the RC5 candidate digest; all recorded evaluator, harness, per-mode port and policy pins; the exact 8-seed × 3-policy matrix; all 192 mode rows; outcome, native reward, stage-to-route arithmetic; retained failed stages; replays; G06 transfer-chain identity/order; parent snapshot restoration around both guest visits; and reported resource bounds. It recomputes per-mode and per-policy summaries from route rows. The self-test probes reject a missing route and a flipped stage result. The generated result is `paired-audit.json`.

The current file passes those checks. The plan seeds are exactly paired across random, scripted and learned conditions. All 24 routes have eight terminal stages and both guest visits; all parent before/after digests match, each visit returns, and host awards are zero. The 192 stages contain 104 non-win outcomes (losses or draws), all retained. No illegal action or cap was recorded; all 192 stages report a matched fresh-simulator replay. G06 reported 17, 16 and 24 cross-venue crossings by policy, 57 total; every route had at least one crossing and preserved the ball identity across strictly advancing transfer ticks.

| Full route set | Random | Scripted | Learned ensemble |
| --- | ---: | ---: | ---: |
| Completed circuits | 0/8 | 0/8 | 0/8 |
| Stops won | 8/64 | 54/64 | 26/64 |
| Mean stops won | 1.00/8 | 6.75/8 | 3.25/8 |

The previous fresh circuit set had 0/8, 2/8 and 0/8 completions, respectively, with 9, 56 and 28 stops won. On the new split, scripted G05 fell from 2 to 1 wins and G06 from 6 to 5; learned G06 fell from 4 to 2. Random G03 fell from 1 to 0. No policy completed all eight, including the script that won 54 individual stops. The route-seed pairing improves policy comparison; it does not establish broad independent-map generalization.

The evaluator strips the reset seed from policy observations and passes only the scoped observation to the policy call. G08 additionally asserts the pattern and seed are absent and recall cue is hidden. The G06 checks follow ball ID and cross-venue events through the side rally. For parent restoration, the evaluator compares the parent observation digest before and after a separately instantiated child stop. That is simulator-wrapper evidence: it does not test the assembled RC5 browser host, iframe lifecycle, compositor or physical input path.

A reproducibility limitation found in `panorama.json` itself: the evaluator records full action tapes in memory and runs a fresh simulator replay, then stores action/observation digests and short selected traces. The panorama alone does not contain the complete action tape or full observation/event transcript for later independent replay. A separate compressed tape and replay command now cover the 450,742 inputs (`node research/qualification/circuit/tapes.cjs --check`); this omission finding is scoped to `panorama.json` alone and does not mean the in-process replay checks failed.

The resource file reports 23.15 CPU seconds, 23.54 elapsed seconds and 137,648 KiB peak RSS against the plan's limits of 900 seconds, 512 MiB and 1.5 million transitions; the panorama records 901,886 transitions. No study was rerun by this audit.
