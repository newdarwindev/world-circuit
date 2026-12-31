# WC09 synthetic meeting partner study

Run from the repository root with the pinned local Godot binary:

```sh
"${WC_GODOT:-godot}" --headless --audio-driver Dummy --path native/project -s res://qa/companion_study.gd
```

This study uses only a generated game state. The agent observes discrete role, object ownership, visible revision facts, turn/deadline, and offered actions. The randomized label remains absent until the inspect action. There is no connection to the desktop, controllers, accounts, scripts, or live game session.

The suite first checks deadlines, hidden labels, stale revisions, interrupted transfers, recovery, premature completion, duplicate completion and seed replay. It then trains a tabular Q learner on seeds 10000–12399 and evaluates random, fixed-script, and frozen learned policies on the same 240 held-out six-event shifts. Each shift contains one start from each task class and each policy receives the same 1440 event starts and 12-turn cap per event. Rewards are +1 for verified transfer, -1 for a false completion, with a small turn cost. Duplicate completion is rejected and reported as a blocked result without a second award. A complete shift requires five verified transfers and an explicit blocked duplicate.

Artifacts:

- `companion-report.json`: aggregate metrics, transition regression results, split, and declared limits.
- `companion-evaluation.csv`: one row per held-out run, with seed/task/policy and outcome.
- `companion-replays.json.gz`: event traces for deterministic replay by seed/task/policy.
- `companion-training.csv`: Q-state growth and epsilon schedule.
- `companion-q-table.json`: frozen game-only table for the optional assistant port. `floor/companion_policy.gd` accepts the same observation schema via `choose_from_observation()` and can load this table.

The recorded run passed all 19 checks. Across 240 held-out shifts (1440 task events) per policy, the learned policy verified 1200 task events and identified all 240 duplicate cases as blocked, with zero false completions; all 240 shifts completed. The fixed script verified 720, identified the same 240 duplicate cases, and made 480 false completions; zero shifts completed. Random play verified 64, identified 189 duplicate cases, and made 859 false completions; four shifts completed. On the 240 interrupted-handoff starts, learned recovery succeeded 240 times; the script succeeded zero times. These results come from the authored simulator rules and should not be read as a generalization claim beyond these six task classes.

These numbers measure a synthetic simulator only. They are not evidence of human acceptance, a real controller test, route-level gameplay, or a release gate.

Run `python3 -B research/meeting/pack_traces.py` from the repository root to check compressed evidence. Both studies generate plain JSON. The checker also compares that output byte for byte with the decoded archives when present. Use `--refresh` only when intentionally updating both reference runs.
