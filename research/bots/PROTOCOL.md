# Game-only bot research protocol

This directory holds CPU-only simulator adapters, policy code, tests, and synthetic reports. It does not launch, control, or embed in the product. Each adapter pins a game source SHA-256 and exposes an `observe()` plus `step(action)` boundary. Constructor options provide the reset boundary; there is no shared native action space or reward scale.

## Adapter and circuit interfaces

Each observation is frozen and includes the mode/rules ID, public state, terminal information, and either a string action mask or a mode-specific control mask. An accepted step returns the next observation and native reward components/events. An out-of-mask action is rejected without advancing. Policies use only the observation and their own prior-observation memory. No adapter exposes hidden future randomness or withheld cue data as policy state.

`research/bots/circuit/harness.js` owns the common evaluation flow: choose a slot-specific adapter, construct a seeded episode, read the public mask, request an action from the slot-specific random/scripted/frozen learned policy, step the native adapter, and record the native terminal result. The G06 object mask is expanded to controls by the harness; other modes retain their native action labels. Circuit normalized reward is the fraction of stops won; full completion means every scheduled stop returns a native win. Raw scores across games are never added.

The learned circuit policy averages each saved run's Q row for a public state and then freezes that per-mode ensemble for evaluation. The tables were trained separately with different budgets. This is not a single shared policy or transfer result. `study.js --fresh-ensemble` writes a separate evaluation using fresh G01 prompts from its held-out order family and fresh circuit seeds; previous evidence is not overwritten.

## Evidence limits

The fixed 60 Hz stepping or mode decision transitions are simulator semantics, not scheduling qualification. Source-derived wrappers may omit browser lifecycle, real keyboard/camera inputs, host bridge behavior, other roles, modes, or venue interactions. G08 ordinary Mimic transitions are hand-transcribed; others extract or call native source functions. The source and parity scope for each is recorded in the port README and report. Local tests are not independent host/browser parity evidence.

All seeds are explicit. Tests pin source hashes and cover deterministic traces, masks, and terminals. Evaluation on a finite authored map or cue family does not establish layout generalization. Once an evaluation seed informs a policy change, use the separately named fresh split/evidence for the next comparison. Preserve the old data and label shared-content limits.

Run only the documented bounded commands from the Source.zip root, which contains `research/bots` and `src/games`. Stock Node.js is sufficient; no install or network access is required. Each report records episode budgets, outcomes, and limitations. Keep CPU and memory runs small; a cap or rejected action is a failure, not silently discarded data.
