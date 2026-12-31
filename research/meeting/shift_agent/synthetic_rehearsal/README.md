# Opt-in practice rehearsal evaluation

This run enables `session.shift.set_rehearsal_mode(true)` after `Session.setup()`. The mode displays Desk choices and the current local cue request. `practice-cue` is an ordinary Session choice only while the requested cue is visible. It uses the real `Shift.from_stean()` validation but produces no Session score or stage receipt.

Reproduce from the repository root:

```sh
godot --headless --audio-driver Dummy --single-threaded-scene --path native/project -s res://qa/shift_agent.gd -- --rehearsal --out research/meeting/shift_agent/synthetic_rehearsal
```

Training used 500 seeds (`120000–120499`): 125 isolated normal-Session starts per contest, each with a public scripted demonstration followed by a Q rollout. Evaluation used held-out seeds `880000–880019`. The script recorded 917 true and 895 false public Deadline captions during training; it used no hidden slip values. The run used 159,635 demonstration decisions and created 25,486 Q states.

| Policy | Full routes | Practice cues | Verified events | Game points | Failed actions | Limiting point |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| Deterministic random | 0/20 | 0 | 0 | 0 | 90 | Pipeline errors or route exit |
| Scripted public-feedback policy | 20/20 | 60 | 280 | 36,500 | 25 | None in this sample |
| Demonstration-initialized Q | 0/20 | 60 | 122 | 13,175 | 12 | Signal Jam reached 20/20; Deadline Duel reached 1/20; 18 budget exits and 2 retry caps |

The script used three local practice cues per route and completed every contest in this sample. The Q policy reached Signal Jam on all 20 held-out routes and Deadline Duel on one. It completed no full route. Practice callbacks add no points and no receipts; score totals come from other actual Session outcomes. This remains a local game simulation, not a live source check.
