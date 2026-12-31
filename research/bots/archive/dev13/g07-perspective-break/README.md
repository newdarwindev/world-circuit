# G07 Perspective Break source-derived policy study

The local adapter extracts Perspective Break's camera projection, correction, bridge, step, and scoring helpers from `dist/dev13/source/src/games/perspective-break/index.html`, pinned at SHA-256 `92e9050ab7e5b14c7dcfe35a689b8e2f55ffefd45c9b38ddc460d7e705777f69`. The source is loaded locally with a narrow deterministic UI shim.

## Reproduce

```sh
node research/bots/g07-perspective-break/make-fixtures.js
node --test research/bots/g07-perspective-break/port.test.js
node research/bots/g07-perspective-break/study.js
```

The observation exposes public camera view, target view, projected edges, seat roles, level, bridge and lock ticks, traveller progress, score, and the legal action mask. Each accepted playing action advances one native simulation tick. A match succeeds after all five rooms; the native timeout counter can terminate a match as a loss after three room timeouts.

## Fixed-budget held-out comparison

Training uses source seed 106 for five runs of 30 episodes, with a 3,000-frame cap per training episode. Evaluation freezes each run's table and uses only source seed 107, with ten independently seeded policy tie breaks per run. The Q state key omits episode seed and uses phase, role, circular target-view delta, bridge activity, traveller step, and a lock bin. Its reward is native score delta plus a small bounded potential for reducing view error and remaining bridge work.

On the 50 held-out evaluations per policy, the route script won 50/50 (95% Wilson interval 0.9286–1.0, mean score 3,275); uniform legal and tabular Q each won 0/50 (upper Wilson bound 0.0714), averaged one room, then lost after three timeouts. All 150 Q training episodes hit the cap without a terminal result; no first-success sample-efficiency point was observed. The learned table failed to improve over its initialization and is retained as a negative result. Details and replay digests are in `training-episodes.csv`, `training-curve.csv`, `evaluation.csv`, `held-out-failures.csv`, and `q-tables.json`.

Seed 106 and 107 cover the source's two route variation bits, so this is a narrow held-out check, not broad layout generalization. The route script directly calls the source camera path helper. These local source-derived results are not independent parent QA replay, browser, device, circuit, or general 60 Hz qualification.
