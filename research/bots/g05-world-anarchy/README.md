# G05 Floor Is Lava source-derived study

This offline simulator uses the native `fresh`, `openRoom`, `vote`, `action`, and `step` functions from `src/games/world-anarchy/index.html`, full file SHA-256 `6e96197fdf79cffea75f546991c7f8d563907947951c694faceb0c65603ce317`. Its gameplay reducer region retains the previously pinned SHA-256 `786b635fe208cbb9cbe0ff5b2a85aa8a7a53fdc2dd0dc4af49f795a334cc285c`; dev22 only adds menu-focus accessibility behavior. It covers the unassisted four-room course with the original seeded platforms and 36-second room clocks.

## Run

```sh
node research/bots/g05-world-anarchy/make-fixtures.js
node --test research/bots/g05-world-anarchy/port.test.js
node research/bots/g05-world-anarchy/study.js
```

The policy sees the public position, current room platform layout, score, hearts, bridge count, ballot options and totals. The adapter excludes the hidden future ballot draw. The action API sends a visible vote or a control key/input and advances exactly one fixed 60 Hz source step. After each source `cleared` state, `next_room` models the existing UI transition to the next course room.

The comparison uses an edge-triggered jump script, uniform legal controls, and a Q table trained on 200 episodes across seeds 12–16. Evaluation uses disjoint seeds 18–22. In the current small run, the script won 5/25, random won 0/25, and Q won 0/25. Q did not outperform the script; this run does not show successful learning. Curves, raw rows, failures, and tables are retained in the artifact folder.

Twenty 300-tick source-derived action traces are also retained with per-tick public-state hashes. Tests compare the wrapper to native `step` on every fixture tick and replay every exported trace. Independent parent QA is still pending. The separate Quarry challenge, browser/device interactions, product integration, full-circuit quality, and general 60 Hz behavior are outside this result.
