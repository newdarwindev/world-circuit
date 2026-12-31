# Multi game synthetic circuit study

`harness.js` drives all eight local game wrappers through one evaluation flow while preserving each mode's action mask, native decision boundary, reward, and terminal result. `normalizedReward` is the fraction of scheduled stops won. Full circuit completion means every stop returned a native win; raw scores across unrelated games are not summed.

`study.js` compares uniform legal random actions, mode-specific scripted policies, and frozen learned policies. The learned suite is one per-mode table ensemble: the harness averages saved Q rows from all training runs for each public state. It does not train one policy across games. Mode budgets and evaluation limits are in each mode report and in the circuit report.

The default route covers G01–G08 using the per-mode held-out tasks. The focused three-stop route uses G04 room 1, G06 held-out venues, and G07 route seed 107. `study.js --fresh-ensemble` writes new, distinctly named circuit evidence with fresh circuit seeds and new G01 prompts from the same declared held-out order family. It is a fresh prompt variant, not a new order family or independent map sample.

## Run

```sh
node --test research/bots/circuit/harness.test.js
node research/bots/circuit/study.js --fresh-ensemble
```

Fresh output files are `ensemble-fresh-report.json`, `circuit-ensemble-fresh-evaluation.csv`, `circuit-ensemble-fresh-stage-evaluation.csv`, and `circuit-ensemble-fresh-failures.csv`. The prior `report.json` and circuit CSVs remain unchanged. Reports include Wilson 95% intervals and per-stop failure attribution. A capped or rejected stage is a failure.

## Limits

This is local source-derived simulator evidence. It does not qualify a browser, product lifecycle, physical input, or 60 Hz scheduling. G01's fresh prompts retain the same held-out order family; G02, G03, G04, and G07 have fixed content families; G05/G06/G08 vary seeded reset state only within their authored rules. The three-stop route is a focused regression, not a random sample of all three-game subsets. The intervals describe trial uncertainty, not independent layout coverage.
