# Stage E game-only policy evidence

**Reference:** verified sealed World Circuit RC5 / dev25, releases/D-RC5/World-Circuit.html (SHA-256 37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346).

This report separates per-game toy studies from the current full-circuit and focused-circuit simulator. The first table is held-out per-game policy evaluation; W-D-L means native wins, draws, and losses. “Mean reward” stays in the stated game-specific unit. It must not be compared across different variants.

## Per-game toy evaluations

| Game / variant | Policy | Trials W-D-L | Mean native reward | Unit |
|---|---|---:|---:|---|
| G01 Last Light | scripted | 25 25-0-0 | 3 | native score points (0–3) |
| G01 Last Light | random | 25 25-0-0 | 3 | native score points (0–3) |
| G01 Last Light | learned | 25 20-0-5 | 2.4 | native score points (0–3) |
| G02 Signal Jam | scripted | 25 25-0-0 | 735 | native score points |
| G02 Signal Jam | random | 25 0-0-25 | 0 | native score points |
| G02 Signal Jam | learned | 25 25-0-0 | 735 | native score points |
| G03 Parcel Pinball | scripted | 25 25-0-0 | 6 | native delivered parcel score points |
| G03 Parcel Pinball | random | 25 2-0-23 | 3.84 | native delivered parcel score points |
| G03 Parcel Pinball | learned | 25 0-0-25 | 0 | native delivered parcel score points |
| G04 Camera Tag Classic | scripted | 8 8-0-0 | 431 | runner native score points (first score component) |
| G04 Camera Tag Classic | random | 8 0-0-8 | -84.5 | runner native score points (first score component) |
| G04 Camera Tag Classic | learned | 12 0-0-12 | -125 | runner native score points (first score component) |
| G04 Camera Tag Shutters | scripted | 8 8-0-0 | 71 | runner native score points |
| G04 Camera Tag Shutters | random | 8 8-0-0 | 8.75 | runner native score points |
| G04 Camera Tag Shutters | learned | 8 0-0-8 | -5 | runner native score points |
| G05 World Anarchy | scripted | 25 5-0-20 | 2280 | native score points |
| G05 World Anarchy | random | 25 0-0-25 | 76 | native score points |
| G05 World Anarchy | learned | 25 0-0-25 | 77.8 | native score points |
| G06 Windowball | scripted | 20 15-5-0 | 0.75 | seat-0 native goals (point count); opponent score reported separately |
| G06 Windowball | random | 20 0-6-14 | 0 | seat-0 native goals (point count); opponent score reported separately |
| G06 Windowball | learned | 20 10-10-0 | 0.5 | seat-0 native goals (point count); opponent score reported separately |
| G07 Perspective Break | scripted | 50 50-0-0 | 3275 | native team score points |
| G07 Perspective Break | random | 50 0-0-50 | 0 | native team score points |
| G07 Perspective Break | learned | 50 0-0-50 | 0 | native team score points |
| G08 Monster Mimic ordinary | scripted | 120 120-0-0 | 12 | native normalized reward units (P1 score / 100) |
| G08 Monster Mimic ordinary | random | 120 0-0-120 | 0.217 | native normalized reward units (P1 score / 100) |
| G08 Monster Mimic ordinary | learned | 120 120-0-0 | 12 | native normalized reward units (P1 score / 100) |

Observed failure shape: G01 learned timed out on all five losses; G02 random lost every run with three errors; G03 Q lost all 25 trials (random lost 23); G04 Classic random and Q lost all 8 and 12 trials to Owl, respectively; G05 Q and random lost all 25; G06 outcomes include draws (script 5, random 6, Q 10); G07 random and Q lost all 50 and each row records three timeouts; G08 random lost all 120 trials (119 failed at round 1, one at round 2). The per-row raw results and failure fields are retained in `GAME-ONLY-RESULTS.json`.

Learned-policy budgets and sample efficiency:

| Game / variant | Training and first-success evidence |
|---|---|
| G01 Last Light | 2,000 Q episodes; first full dev clear at 50–100 episodes in all five runs. |
| G02 Signal Jam | 500 Q episodes; no checkpoint sample-efficiency measure recorded. |
| G03 Parcel Pinball | 500 Q episodes; no held-out card win in any run by the 500-episode budget. |
| G04 Camera Tag Classic | 9 Q episodes total; 85% route-teacher actions; no development or held-out win. |
| G04 Camera Tag Shutters | 6 Q episodes total; 85% route-teacher actions; no held-out win. |
| G05 World Anarchy | 200 Q episodes; no held-out win in any of five runs. |
| G06 Windowball | 100 one-step contextual-bandit episodes on side-rally; 10/20 wins, 10 draws. |
| G07 Perspective Break | 150 Q episodes total; one public route demonstration per run; no full success, runs hit the 3,000-frame cap. |
| G08 Monster Mimic ordinary | 2,000 Q episodes; all five runs first cleared development at 50 episodes. |

For Shutters, a native win does not mean the five-gate challenge goal was completed: random won 8/8 but averaged 0.875 runner gates and 3 tags. The scripted policy won 8/8; learned won 0/8 and averaged one gate before three tags.

The scripted policies are source-informed baselines, and some receive directly visible cues or route demonstrations. The random baseline samples legal public actions. Q-learning state, reward shaping, training budgets, and supervision differ by game. Consequently, these are within-game comparisons, not a leaderboard of one common algorithm.

## Current circuit simulator

The full route uses G01–G08; the focused route uses G04, G06, and G07. Circuit W-D-L is per complete route: success requires every selected stop to win. Mean normalized reward is successful stops divided by scheduled stops. Native per-game rewards are not added together.

| Route | Policy | Episodes W-D-L | Mean normalized reward | First failed stop counts |
|---|---|---:|---:|---|
| full-eight-stop | random | 8 0-0-8 | 0.1406 | g02-signal-jam:loss × 8 |
| full-eight-stop | scripted | 8 2-0-6 | 0.875 | g05-world-anarchy:loss × 6 |
| full-eight-stop | learned | 8 0-0-8 | 0.4375 | g03-parcel-pinball:loss × 8 |
| heldout-three-stop | random | 12 0-0-12 | 0 | g04-camera-tag:loss × 12 |
| heldout-three-stop | scripted | 12 9-0-3 | 0.9167 | g06-windowball:draw × 3 |
| heldout-three-stop | learned | 12 0-0-12 | 0.1667 | g04-camera-tag:loss × 12 |

Per-stop outcomes, full-eight-stop (W-D-L):

| Stop | Random | Scripted | Learned ensemble |
|---|---:|---:|---:|
| g01-last-light | 8 8-0-0 | 8 8-0-0 | 8 8-0-0 |
| g02-signal-jam | 8 0-0-8 | 8 8-0-0 | 8 8-0-0 |
| g03-parcel-pinball | 8 1-0-7 | 8 8-0-0 | 8 0-0-8 |
| g04-camera-tag | 8 0-0-8 | 8 8-0-0 | 8 0-0-8 |
| g05-world-anarchy | 8 0-0-8 | 8 2-0-6 | 8 0-0-8 |
| g06-windowball | 8 0-4-4 | 8 6-2-0 | 8 4-4-0 |
| g07-perspective-break | 8 0-0-8 | 8 8-0-0 | 8 0-0-8 |
| g08-mimic | 8 0-0-8 | 8 8-0-0 | 8 8-0-0 |

Per-stop outcomes, heldout-three-stop (W-D-L):

| Stop | Random | Scripted | Learned ensemble |
|---|---:|---:|---:|
| g04-camera-tag | 12 0-0-12 | 12 12-0-0 | 12 0-0-12 |
| g06-windowball | 12 0-3-9 | 12 9-3-0 | 12 6-6-0 |
| g07-perspective-break | 12 0-0-12 | 12 12-0-0 | 12 0-0-12 |

The circuit “learned” condition freezes the mean of the saved per-mode Q tables. It is neither a single cross-game policy nor transfer learning. The runs are small (8 full and 12 focused route seeds per policy), so rates have wide uncertainty. Coverage is narrower still for some toy studies: G01 has five held-out prompts, G02 holds source content seed 104 fixed, G03 holds seed 1729 and P03 fixed, G04 has two authored rooms, G05 has five held-out environment seeds, G06 has four held-out venue IDs, G07 has one held-out source seed with only two route variation bits, and G08 has 24 held-out cue permutations. Repeated policy-seed rows do not increase the number of independent content families.

## Scope and limits

All scores and outcomes are simulator records derived from pinned game source and public observations/actions. They are not physical-device or browser gameplay evidence. Wrapper fidelity differs: several adapters call/extract source helpers, G07 uses a narrow deterministic DOM shim, and ordinary G08 Mimic is hand-transcribed. Its separate 20-episode / 820-step Node VM parity check with three supplemental loss cases does not qualify pixels, accessibility, real input, compositor timing, or browser lifecycle. Fixed-step transitions are game semantics, not a scheduling qualification. Read each per-port README and JSON report for source, split, parity surface, and caveats.

Regenerate the machine aggregate with node research/bots/build-game-only-results.js; validate active evidence with node research/bots/check-active-evidence.js. The check excludes the archive.
