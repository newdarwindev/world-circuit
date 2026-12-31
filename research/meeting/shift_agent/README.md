# Zoo Shift game-only agent study

This benchmark uses the actual `Session` and `Shift` handlers, fictional game state, and local fixture data. It does not connect to devices, inspect real tasks or mail, or use human observations. Actions go through `Session.handle()`; scores, errors, and route success come from the game.

## Ordinary control

Reproduce the rehearsal-off control with:

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --path native/project -s res://qa/shift_agent.gd
```

It trains Q for 500 full-route episodes on seeds `120000–120499`, then tests deterministic random, scripted, and trained policies on held-out seeds `880000–880019`. The report, CSVs, Q table and compressed per-decision replay are in this directory. The test writes the uncompressed replay alongside the archive.

| Policy | Full routes | Verified events | Game points | Failed actions | Limiting point |
| --- | ---: | ---: | ---: | ---: | --- |
| Deterministic random | 0/20 | 0 | 0 | 90 | 10 route exits; 10 retry caps |
| Scripted | 0/20 | 80 | 8,000 | 60 | Desk Raid retry cap |
| Trained Q | 0/20 | 80 | 8,000 | 0 | Desk Raid decision budget |

The ordinary mode hides Desk workstation option values from this policy and provides only `cancel` at the source confirmation. The original study at `d9253e7` exposed an inspection shortcut that moved the camera instead of displaying the slip. A new interface check requires the dedicated slip panel to preserve camera position and score. The policy still ignores the optional detail panel.

## Observation contract

Policies see `Shift.board_snapshot()`, `Session.line()`, and the IDs and labels from `Session.choices()`, plus a no-input `wait` action. Memory is limited to revealed Signal Jam symbols, public Deadline feedback, and the agent’s own Desk cursor inputs. Hidden `Shift.JOBS` targets, `Shift.SLIPS` truth before feedback, concealed Signal Jam order, `demo_choice`, and harbor source receipts are excluded.

## Opt-in practice rehearsal

After `Session.setup()`, a room may opt in before starting a contest:

```gdscript
session.shift.set_rehearsal_mode(true)
```

Rehearsal is off by default. In this mode the board displays Desk option labels, then the currently requested local cue, revision, and slip. `Session.choices()` adds `practice-cue` only while that eligible cue is visibly displayed. `Session.handle("practice-cue")` validates the current graph entry through the existing `Shift.from_stean()` path with source `practice`. It advances the game animation without adding Session score or a stage receipt. The board labels this mode as practice with no production receipts or points.

The second study is separate from the ordinary control artifacts:

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --path native/project -s res://qa/shift_agent.gd -- --rehearsal --out research/meeting/shift_agent/synthetic_rehearsal
```

This run pairs 500 public scripted demonstrations with 500 online Q rollouts, starting 125 isolated Session episodes at each contest. Training uses only seeds `120000–120499`; evaluation still uses `880000–880019`. The learned Deadline prior is estimated from public captions observed during training. It does not read hidden slip values.

| Policy | Full routes | Practice cues | Verified events | Game points | Failed actions | Limiting point |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| Deterministic random | 0/20 | 0 | 0 | 0 | 90 | Pipeline errors or route exit |
| Scripted public-feedback policy | 20/20 | 60 | 280 | 36,500 | 25 | None in this sample |
| Demonstration-initialized Q | 0/20 | 60 | 122 | 13,175 | 12 | Signal Jam reached 20/20; Deadline Duel reached 1/20; 18 budget exits and 2 retry caps |

The scripted policy completed all four contests in the held-out rehearsal sample. The Q policy reached Signal Jam on all held-out routes and Deadline Duel on 1/20, but did not complete a full route. Practice cues validate a local exercise without granting points or a production receipt. The 500 demonstration episodes and Q rollouts used actual game outcomes; the artifacts report the two methods separately.

## Limits and evidence

`evaluation-replays.json` records public observations, action sets, selected actions, acceptance, score, errors, and outcomes for reproducible episodes. `training.csv` records the curriculum starts and demonstration counts. `report.json` records policy splits, checks, metrics, hidden-data exclusions, and the rehearsal interface.

These results describe only the fictional local game. They do not show human acceptance, real-world ability, or validation against a live Paper Bay source.
