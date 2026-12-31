# Multi game synthetic circuit study

`harness.js` exposes one evaluation contract over the existing game wrappers: construct a seeded mode episode, read its frozen public observation/action mask, choose one legal public action, step once, then record the native terminal result. Mode-specific action spaces and score scales are preserved. `normalizedReward` is the fraction of required stops won; full circuit completion requires every one of eight stops to terminate with a native win. Raw game scores are never summed across unrelated games.

`study.js` compares three suites:

- **Random:** each mode's uniform legal policy.
- **Scripted:** the existing mode-specific public cue/memory/planning script.
- **Learned:** the fixed offline table from that mode's small training study. The policy table is frozen during circuit evaluation.

The full route covers G01–G08 and uses each mode's published held-out task where one exists. The focused three-stop route is G04 room 1, G06's four held-out venue IDs, and G07 seed variation 107. Every circuit seed maps deterministically to a distinct per-mode reset and a separate policy RNG seed; G01, G02, G04, and G07 still repeat deterministic content families as recorded in the report.

## Run

```sh
node --test research/bots/circuit/harness.test.js
node research/bots/circuit/study.js
```

The study writes circuit and per-stage CSVs, a first-failure CSV, and a JSON report with Wilson 95% intervals and learned-table hashes. A capped or rejected stage is a failure. Existing per-mode reports retain each native reward definition, training curve, sample-efficiency result, and failure record.

## Limits

The learned suite combines separate per-mode tables with different training budgets; it does not train one policy across the circuit. The held-out three-stop route focuses on G04/G06/G07 and is not a random sample of all three-game combinations. Repeated policy seeds on one deterministic task are not independent layout evidence. These are local source-derived simulations, not browser, product, physical-device, or general 60 Hz qualification.
