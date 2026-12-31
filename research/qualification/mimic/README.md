# Stage E G08 Monster Mimic qualification

This is a bounded game-only study of ordinary, unassisted Monster Mimic through the existing G08 simulator adapter. It compares a cue-memory script, uniform legal actions, and five separately trained frozen tabular Q policies. The simulator exposes only demonstration cues as they occur, then hides the recall cue and supplies the legal action mask.

The study runs 5 training seeds × 400 training episodes and 200 held-out reset seeds per training seed. Every held-out seed is paired across all three policies (3,000 evaluation rows). The 200 reset seeds per run span 24 held-out full-permutation content families, each used 8 or 9 times. These repeats are distinct simulator episodes, not new content families. The training, development, and held-out full permutations are disjoint.

## Reproduce

Run from the project root with stock Node.js:

```sh
umask 077
node tests/integration/mimic-parity/run-v2.cjs
node --test research/bots/g08-mimic/port.test.js research/bots/g08-mimic/study.test.js
node research/qualification/mimic/study.js
node --test research/qualification/mimic/test.js
```

`study.js` refuses to start if the game source, fresh parity fixture, or integration parity result differs from the recorded SHA-256 pins. It writes only within this directory. The Q policy is frozen before held-out evaluation. Each held-out policy episode is replayed once and must reproduce the action sequence, score, outcome, and adapter replay digest.

## Results and limits

See `report.json`, `training.csv`, `development.csv`, `evaluation.csv`, and `q-tables.json`. The paired hierarchical bootstrap resamples the five training-seed groups and then paired episodes within each selected group 10,000 times for clear-rate and return differences.

This task covers no other Director Cut scene, assisted mode, game, browser surface, device, or physical input. Response timing is centered in the game's allowed window; reported decision latency measures only local policy computation. The memory script copies cues observed during the public demonstration and is a strong task-specific baseline. The 20 native fixture episodes and three added loss-boundary cases establish narrow Node VM state/text/control parity only.
