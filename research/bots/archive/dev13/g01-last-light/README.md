# G01 Last Light source-derived study

This is a CPU-local study of the ordinary, unassisted Last Light toy. It extracts `parse`, `init`, `goal`, `status`, `inputGame`, and `advance` from the read-only source `dist/dev13/source/src/games/portal-arcade/index.html`, pinned snapshot SHA-256 `ee0246f7a6071459585887ad1c112c439796422b90e07460a92f347042281607`. Source pin targets the frozen Stage B integration snapshot in `dist/dev13/source`.

## Run

```sh
node --test research/bots/g01-last-light/*.test.js
node research/bots/g01-last-light/study.js
```

The study is bounded to five learned tables with 400 episodes each. It writes raw training episodes, training and development curves, 75 held-out evaluation records, failures, learned tables, 20 proposed QA parity traces, and a manifest with source and artifact hashes.

## Observation and experiment

The source parses bounded prompt text into one of six order families. The rendered goal shows the full order, and the public status string names the next lamp. The policy receives those visible strings and the legal actions `wait`, `1`, `2`, and `3`. A correct key advances source points; a wrong key resets points to zero but leaves the episode playable. The regular unassisted timer is 20 seconds at 60 Hz. No seeded randomness occurs after prompt parsing.

The comparison has three policies: a script that follows the visible next-lamp cue, uniform random among the three lamp keys, and a Q table trained on the same visible cue. Four order families are used for training, one for development, and one for held-out evaluation. Each partition has prompt variants, but those variants are not independent layouts. The Q learner uses three cue states and three actions, alpha 0.2, gamma 0.9, and epsilon declining from 0.8 to 0.05.

In the current deterministic run, the script cleared 25/25 held-out trials in three frames on average; uniform random cleared 25/25 in 46.24 frames; the learned table cleared 20/25 and timed out five times. First full development clearance was reached at 50–100 training episodes depending on run. These results show no learning advantage over the direct visible-cue baseline. They are especially sensitive to the source revealing the complete answer and allowing one input each 60 Hz frame.

## Fidelity limits

The simulator calls the extracted native parser and game functions. Tests cover the source pin, all six prompt-derived orders, correct and incorrect input, timeout, action masking, and visible observation fields. Source parity is still pending independent QA comparison of 20 fixed traces. This is not a headless-browser, input-event, full-circuit, or general 60 Hz qualification. It covers only the regular Last Light toy; it makes no claim about the other G01 toys or circuit flow.
