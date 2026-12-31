# G03 Parcel Pinball source-derived study

This local-only simulator extracts the source game catalog and fixed-step Parcel transition functions from `dist/dev13/source/src/games/game-mutation/index.html`, SHA-256 `c42470891007681327c6e797800ad118d0121682b0b00f641b0b3c639fcc7aa8`. The port uses the native `targetId`, `aim`, `move`, `act`, `arrive`, `tick`, and `checkEnd` functions. It does not edit the game or its adapters.

## Run

```sh
node --test research/bots/g03-parcel-pinball/port.test.js
node research/bots/g03-parcel-pinball/study.js
```

The study uses standard Node only and a fixed source seed of 1729. It compares a script that follows the visible target hint, uniform random legal actions, and a small tabular Q learner. Five tables train for 100 episodes each on the baseline and source cards P01/P02; P03 is reserved as the held-out rules task. In the repeatable run, the script cleared 25/25 held-out records, random cleared 2/25, and Q cleared 0/25. The Q table did not transfer within 100 episodes. Training rows, reward and held-out curves, Q tables, failures, 20 full action/state-digest traces, and a source/artifact-hash report are retained.

## Source interface and limits

An accepted action is one source game tick at 60 Hz. Observations show the source hint, aim position, score, delivery count, public rule values, and whether a parcel is visibly in flight. The script uses the hint’s target shape and adjusts aim until the native `aim()` result is on target, then launches. The Q state uses visible rules, target shape, aim position, and flight status.

The source fixes seed 1729 and the baseline rules to one allowed wall bounce, one gate point, and 30 seconds. It has no per-episode random layout. P03 changes one authored rule value; it does not create a new target layout. Results show narrow rule-card transfer behavior and do not establish layout generalization. The visible target cue also gives the scripted baseline direct information.

The adapter includes a small DOM shim for drawing-only calls while invoking native pure transitions. The 20 prepared fixtures include each action and a SHA-256 digest of every resulting public observation for independent QA replay. Until parent QA checks these traces against a separate execution, the report remains source-derived with parity pending. This does not qualify browser event scheduling, the full mutation series, the other G03 toys, the whole circuit, or general 60 Hz performance.
