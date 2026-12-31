# G08 Monster Mimic source-derived research port

This is an offline game-only simulator port of ordinary unassisted Monster Mimic. It is derived from `src/games/director-cut/index.html`, SHA-256 `5c4c8be34487f8ce3916c538bfe530dadcfa6f7ae5bd1d5fd8cea19894fe85c`. The port resolves this path from Source.zip and does not depend on `dist` or private files.

## Run

```sh
node --test
node study.js
node study.js --fresh-parity
```

The test command uses Node’s built-in test runner and no packages. The study is deliberately small: five fresh tables, 400 training episodes each, and 24 held-out full pattern permutations per table. Development evaluation runs at 50-episode checkpoints. All work is CPU-local and uses deterministic seeds. The first command writes the original named evidence. `--fresh-parity` writes distinct `fresh-*` CSV/table files, `fresh-parity-fixtures.json`, and `fresh-report.json`; it preserves earlier evidence and tables. The current report is `fresh-report.json`; `report.json` is marked superseded.

## Exact port scope

The ordinary Mimic pattern is one Fisher–Yates permutation of move IDs `0..4` using the game’s LCG. The source exposes prefixes of lengths 3, 4, and 5 in order. The adapter returns one public cue at a time during the demonstration; response observations contain no cue or pattern. Policies may retain only cues they previously observed. During recall, the legal mask is the five move IDs until one response is recorded. Correct moves award the source’s 70 or 100 points and wait for the response deadline before advancing. A wrong or mistimed move records visible feedback (including the expected move when the move was wrong), disables further moves, and ends the attempt as a loss at the response deadline. `advanceResponse()` models that source clock transition; it is not a player action. Clearing all three phrases finishes the unassisted 12-move match. Timing policies choose the center of each public response window.

The app’s Step toggle and separate Beat take challenge are excluded. Step is marked assisted by the game’s `finish` call; Beat take has its own seed, windows, retry behavior and assist path. Neither is folded into these results.

The adapter API is `new MimicEpisode({seed,rules})`, `observe()`, `step(action,{elapsedMs})`, and `advanceResponse()`. During `watch`, `ready`, and `next`, `continue` is a synthetic transition for the deterministic demonstration/clock boundary. During `live`, legal actions are 0 through 4 until a response is recorded; thereafter the native response deadline is advanced separately. A rejected action leaves the snapshot unchanged. Reward is the source score delta divided by 100. The tabular learner uses the visible demonstration memory cue as state, receives +1 for a correct source-scored move and -1 for a wrong or timed-out move, and uses alpha .2 and gamma .95. Exploration declines linearly from .8 to .05 through the first 80% of training.

## Current preliminary comparison

`fresh-report.json` records five independent tables, 2,000 train episodes, and 360 held-out rows (24 held-out patterns × five tables × three policies). In the corrected run, the memory script and tabular table both clear 120/120 held-out episodes; uniform legal actions clear 0/120. The script copies each move it observed during the public demonstration. The Q table learns the action mapping from that same memory feature, so it ties the script; the result does not show a learned advantage. It also demonstrates only 24 distinct held-out pattern families, not 200 distinct paired tasks per seed.

The training curve uses source score and clear rate; the development curve records the first checkpoint with 24/24 clear patterns. `held-out-failures.csv` retains every failed evaluation. Per-run metrics and paired success differences are in the report. There is no confidence interval in this early small run.

## Fidelity and limits

The local tests check source pinning, exact seeded RNG parity, public cue timing, action masks, score/timing windows, wrong-move feedback, delayed terminal timing, and deterministic replay. The native recheck passed for 20 fixture episodes / 820 steps and three supplemental wrong-action, late-correct, and no-response loss cases. The exact evidence is `native-parity-report-v2.json`, SHA-256 `3c807a6f50b2bac4418c3505f2e9183323a3fc72f45f9e8ea9d15fbc53576de5`. Native execution uses the pinned inline game script in a Node VM with stub DOM, RAF clock, and WCBridge. This confirms only recorded state/text/control transitions; it does not cover browser rendering, pixel or accessibility parity, real keyboard dispatch, compositor, or physical timing. Assisted mode and Beat Take remain excluded. No hosted inference, UI control, game embedding, user data, or product changes are involved.
