# Grounded game-only policy study

This benchmark calls the checked-in `Session` / `Shift` game code directly. Every scored command goes through `Session.handle()` and every wait/animation through `Session.advance()`. The benchmark runs headless with Godot's Dummy audio driver. It does not open a room view, controller, desktop, browser, mail service, or remote system.

## Observation boundary

The learned policy receives only `Shift.board_snapshot()` and the IDs currently returned by `Session.choices()`. That snapshot exposes the marker, target and tolerance band which the board paints for the player. Camera script play may also read `Shift.line()` and the public choice labels. The policy never reads `Shift.target`/`demo_choice` directly as private fields, receipt records, hidden answer arrays, or source fixture state. The `Session` handler uses its real internal outcome as the training reward.

The simulator starts the Pipeline at its real first turn and drives all four passes. The camera benchmark starts at the real Deadline Duel turn 3 resume checkpoint and drives the three camera demos; it is a checkpoint benchmark, not a claim that the other three mail turns were completed.

## Policies and timing variation

- **Random:** samples among wait and commands present in the live choices on that track (including the Pipeline's non-scoring screen check). It does not synthesize unsupported input IDs.
- **Script:** the Pipeline waits for the center 72% of the public scoring band and passes. At camera checkpoints it maps public instruction words to public choice labels, then uses the same timing rule.
- **Learned:** a small tabular Q learner trained on 600 actual game-only episodes. It waits only when visibly outside the actual scoring band, then learns when to act inside the band and which offered camera choice succeeds. It receives +1 from the actual signed game receipt, -1 for a rejected pass/choice, and a small wait cost. It uses no scripted camera answer mapping.

Training seeds are 100000–100599. Evaluation uses disjoint seeds: 900000–900119 for Pipeline and 950000–950119 for the camera checkpoint. For each route and seed, all three policies get the same pre-generated poll and input latency plan: 3–7 frames between observations and 1–3 frames before a command reaches the game. The seed controls the sampled polling and delay. Each evaluation route has 120 attempts per policy.

## Latest run

The headless QA run passes all 14 transition, hint and replay checks. Each policy completed all 120 Pipeline routes except random (0/120); script and learned each earned the full 48,000 game points with 480/480 pass turns and no rejected inputs. The learned policy used 4,044 decisions across those routes versus the script's 4,428 (8.7% fewer observations at the same outcome). Random earned 1,600 points, verified 16/480 turns, and incurred 360 game errors, with 120 stuck routes.

For the 120 camera checkpoints, script and learned each completed all 120 and earned 45,000 points from 360/360 correct demos with no rejected choices. Learned used 3,071 decisions versus the script's 3,212 (4.4% fewer observations at the same outcome). Random completed 0/120, verified one demo, and incurred 360 game errors, with 120 stuck routes. Learned ties the script on route completion and game score here; the recorded difference is fewer decisions, not a higher success rate.

Artifacts from the reproducible run:

- `report.json` — seed split, aggregate measures, checks and limits.
- `evaluation.csv` — one row per policy/seed/route.
- `evaluation-replays.json.gz` — sampled observations and attempted IDs for deterministic replay.
- `training.csv` — learner schedule checkpoints.
- `q-table.json` — frozen game-only state/action values.

`floor/rehearsal_coach.gd` offers an optional one-turn Pipeline timing hint. It is proposal-only, uses the public board snapshot and current legal choice, requests player confirmation, and goes silent outside the band. It is not wired to the room UI by this change.

The results are simulation evidence only. They do not establish human acceptance, controller behavior, visual timing on a physical display, or product release readiness.

Run the full benchmark and its regressions:

```sh
"${WC_GODOT:-godot}" --headless --audio-driver Dummy --path native/project -s res://qa/grounded_agent.gd
```

Run `python3 -B research/meeting/pack_traces.py` from the repository root to check compressed evidence. Both studies generate plain JSON. The checker also compares that output byte for byte with the decoded archives when present. Use `--refresh` only when intentionally updating both reference runs.
