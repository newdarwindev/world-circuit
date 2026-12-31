# Circuit qualification · WC-E-PANORAMA-1

Eight game-only adapters have bounded public observations and legal actions. Three strategies face identical starting observations at each stop. A fresh simulator replays each input sequence. No web interface, device input or saves participate. Eight integrated browser wins are a separate product check.

| Strategy | Stops won | Mean fraction won | Entire circuits won | Crossings |
|---|---:|---:|---:|---:|
| Hand-written specialists | 54/64 | 0.84375 | 0/8 | 16 |
| Frozen learned specialists | 26/64 | 0.40625 | 0/8 | 24 |
| Uniform legal controls | 8/64 | 0.125 | 0/8 | 17 |

Eight wins are required for a clear. Every route traversed eight stops and transferred the ball at least once. All 104 non-wins including draws are retained. The script cleared only one of eight Lava seeds and drew three rallies. Learning cleared the light prompts, Signal Jam and Mimic, plus two rallies. Random succeeded only in Last Light. Those eight prompt outcomes merit care when interpreting that task’s difficulty.

These routes use new seeds. Several maps and rule contexts repeat. The conditions in `plan.json` are fixed. Paired seeds reduce noise but do not prove generalization. The previous ensemble under `../../bots/circuit` won two full scripted circuits on a different split. Its focused route had fewer stops. The courier proposal is a separate toy. No results are pooled.

## Reproduction

Run from the extracted source root on the recorded Node version.

```sh
node --max-old-space-size=384 research/qualification/circuit/tapes.cjs --check
node --max-old-space-size=384 research/qualification/circuit/evaluate.cjs --check
node --test research/qualification/circuit/replay.test.cjs
python3 -B tests/qualification/e-audit/paired.py --check
```

The first command reads `actions.json.gz`, a bounded JSON object with format `wc.actions/1`, panorama SHA-256 and tapes keyed by zero-based trial, policy and game ID. It replays 450,742 decisions without consulting policies. Every start digest and rolling digest of actions, resulting observations, events and native rewards must match. The second command re-executes the study and compares every byte of the panorama. It includes 201 additional response-clock transitions in each pass. Resource samples stay out of the deterministic digest. The original study used 23.15 CPU seconds and 137,648 KiB peak resident memory.

The simulated guest checks retain a suspended parent observation while a child runs. They do not operate the hub. Camera Tag visits a Portal host. A CPU rally starts at Cinder, Fold or Echo. Each transfer checks ball identity, monotonic ticks, linked venue and non-cancellation. Windowball circuit rewards use goal difference, while the smaller independent table reports left-player goals. Ordinary Mimic earns one unit and 100 points per match.

Each specialist uses its own training budget. Several use demonstrations. Per-task counts, available checkpoints, failure rows and sample budgets are in `../../bots/GAME-ONLY-RESULTS.json`. The memory script stays preferred on the larger ordinary Mimic sample. No learned policy is promoted to a player or embedded in the game.
