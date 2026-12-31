# G02 Signal Jam source-derived study

This directory contains an offline simulator and policy comparison for one approved Zoo Shift mode: solo pass-and-play Signal Jam. It extracts the native `signal` mode from a pinned snapshot of `dist/dev13/source/src/games/zoo-shift/index.html`, SHA-256 `f4bd8fbad341d4228a1ad583e0a378fb7d79fe2548a7ee68a0f42108f1fa70f6`. Source pin targets the frozen Stage B integration snapshot in `dist/dev13/source`.

## Run

```sh
node --test research/bots/g02-signal-jam/port.test.js
node research/bots/g02-signal-jam/study.js
```

The simulator calls the source’s native random generator, round, render, and action logic. A small DOM shim lets the native mode functions run locally. Its observation shows the code only during transmitter view, and the shuffled room legend only during receiver view. Policies can remember previously observed code values.

The repeatable experiment trains five tabular policies for 100 episodes each and compares 25 evaluation records per policy against a public-memory script and a uniform random baseline. All resets use the source content seed 104, so these records repeat one deterministic sequence family. The current run cleared 25/25 with the visible-memory script, 0/25 with random actions, and 25/25 with the Q table. The table ties the direct script and shows no learning advantage.

`parity-fixtures.json` retains 20 action traces and SHA-256 hashes for each public observation. The local tests replay these records against the port. Independent parent QA comparison is still required before claiming source parity. Only solo Signal Jam is covered; this result does not apply to the other Zoo Shift modes, duo play, the full shift, circuit performance, or general 60 Hz behavior.
