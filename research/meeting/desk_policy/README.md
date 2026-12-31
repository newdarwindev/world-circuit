# Desk route policy study

Set `GODOT_BIN` to an approved Godot 4.5.1 executable and run this command from the repository root.

```sh
: "${GODOT_BIN:?Set GODOT_BIN to Godot 4.5.1}"
"$GODOT_BIN" \
  --headless --audio-driver Dummy --single-threaded-scene \
  --path native/project -s res://qa/desk_policy.gd
```

The runner’s default output is the ignored repository directory `out/study-desk/`. An optional `--out PATH` accepts either a repository-relative path or an absolute path. The runner creates numeric-only `training-probes.json`, `numeric-q-table.json`, `heldout-results.json`, `summary.csv`, and `report.json`. It stores no fixture payload or prompt text.

The absolute-path form is:

```sh
"$GODOT_BIN" \
  --headless --audio-driver Dummy --single-threaded-scene \
  --path native/project -s res://qa/desk_policy.gd -- --out "$PWD/out/study-desk"
```

To verify that the regenerated study data matches the committed evidence byte for byte, run:

```sh
for file in report.json numeric-q-table.json training-probes.json heldout-results.json summary.csv; do
  cmp "out/study-desk/$file" "research/meeting/desk_policy/$file" || exit 1
done
```

The latest default and absolute-path reruns both passed the five QA checks and matched all five committed data files byte for byte.

## Method

The study runs the actual `Session` and `Shift` game in explicit local rehearsal mode. The scripted policy follows the public rig prompt and workstation instructions. The learned workstation policy performs 27 training probes: each of the three public task turns is tested with all nine pairs of legal numeric button slots in separate training-seed sessions. It labels a pair positive only when the game exposes its ordinary practice-confirmation button. A 27-entry reward table stores those game-observed outcomes and chooses the highest-reward pair for each turn. This table learns workstation pairs only; visible rig matching stays scripted for both routes.

On a successful pair, the fixture adapter invokes the visible legal practice-confirmation button through the regular Session UI. It does not call an internal callback directly. The test checks that every accepted practice confirmation adds zero score and zero game receipt.

Training probe seeds are `230000–230026`. The held-out cohort is `980000–980019`, fixed separately and never queried during training. A deterministic replay check repeats the first learned held-out route.

No supported public rehearsal API changes the workstation option order. The study therefore does not perturb option positions; the learned numeric-slot policy is only validated against the existing displayed order and may not transfer to a reordered display.

## Results

The final run passed all five checks. Training found one publicly confirmed pair for each task after nine probes per task. On 20 held-out routes, the scripted policy completed 20/20; the learned policy completed 20/20; the random legal-action baseline completed 0/20. Scripted and learned routes each had zero game errors and made 60 practice confirmations total. All 60 confirmations added zero points and zero receipts. The first learned held-out route replayed identically in 23 decisions.

## Scope

This is an offline game rehearsal using the approved synthetic fixture. The optional dependency is the local PB-01 synthetic/offline fixture generator; the game’s portable local fixture is used when that dependency is unavailable. Evidence contains only numeric action slots, seeds, outcomes, and score totals. It makes no claim about an external browser, workspace, production approval, or user acceptance.
