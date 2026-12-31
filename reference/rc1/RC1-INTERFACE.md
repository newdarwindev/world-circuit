# The interface that shipped in the local candidate

**C1 RC1 · b17 · 29 December 2026 UTC · internal review**

The builder creates one offline document with one host and eight embedded HTML games. It injects a small, versioned JavaScript interface into seven games. Camera Tag retains its qualified C1 transport and shares the host's result checks. Portal Arcade opens that single Camera Tag module. The game assets and simulations run inside the browser. There is no external service requirement.

The build SHA-256 is `bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec`. The matching `revision.sha256` identifies the 40 inputs and derived files. See `observed-examples.json` for exact wire messages and normalized results from independent test sessions. Short run IDs recur across the sessions in that file.

## Which record to trust

The C1 contract notes preserve the state of the first review. Two references to the earlier gate in `work/shared/contract/README.md` and `c1-samples.json` still use the old filename. The sealed test inputs were kept unchanged. Use these files and their embedded application digests when comparing observations.

| Application | Evidence under `work/` | What it establishes |
|---|---|---|
| First working copy `1fbdb3d5…` | `qa/initial-evidence.json` | First loss-path gate, before the focus correction |
| Qualified C1 fallback `af05261f…` | `qa/evidence.json`, `qa/duo-results.json`, `qa/focus-comparison.json`, `qa/storage-results.json`, `validation/b17/win-storage-lkg.json` | Repeated gate on C1, both kinds of wins, focus, storage and reload |
| RC1 `bd9d88f8…` | `validation/b17/camera-gate.json`, `solo-runner.json` and `duo.json` in the same directory | Timed loss-path gate and separate CPU and two-seat wins after all eight packages were combined |

The C1 title in the hub is the compatibility line. Use the document title, build manifest and digest to identify RC1. The fallback file changes only the host, Portal Arcade and Camera Tag relative to R1. The other six modules were integrated after that checkpoint.

## Mode integration

The declaration in `work/shared/contract/wc-bridge.d.ts` describes the game-facing surface. The executable definitions are `candidate/bridge.js` and `candidate/attempts.js`. The following example illustrates the order. Actual modes derive the score and outcome from gameplay.

```js
// An eligible attempt begins. No identifier is returned to the game.
window.WCBridge.begin()

// At an actual terminal state, submit one outcome and the final assist flag.
window.WCBridge.finish({ outcome: "win", score: [5, 0], assisted: false })
```

- Call `begin()` once at the start of an eligible attempt. A new start replaces an unfinished attempt. `abandon()` cancels an open attempt. Finish and abandon both close it. Practice, pausing or watching a replay creates no standalone result.
- `finish` accepts `win`, `loss` or `draw`, two signed 32-bit integer scores and a Boolean `assisted`. The game decides the outcome according to its rules. Never infer a universal winner from the larger score slot.
- Only Windowball exposes `matchStats({rally, bankShot})`. A nonnegative integer rally and Boolean bank-shot observation can accompany the finish once per attempt. The host checks the score bounds, outcome and summary before changing the match record.
- A bridge message carries `ndwc:attempt`, the mode, version, visit number, incrementing attempt and action. The host accepts messages from the current player frame. It checks the visit, game and version, maps attempts to host-issued identities and retains the latest 32 attempt mappings for a visit.
- The host generates `entryId`, `runId` and `resultId`. A retry keeps the entry and advances the run. A result ID must equal `result-` followed by its run ID. Matching repeats are duplicates. Changed repeats are conflicts. Cancelled or superseded runs are stale. These outcomes do not award progress.
- The host's public `wcSnapshot()` returns copies for diagnostics. It has no role in deciding a round's winner. Session counters, visible history and lifetime profile revision measure different things.

## Camera Tag routes

Both use `camera-tag`, version `v1` and the same embedded game hash. The host injects a launch identity and listens for `ndwc:finish`, `ndwc:quit` and `ndwc:again`. The child can receive a new `ndwc:identity` for a retry within its entry. The normalized ledger uses `modeId`. The Camera Tag wire message uses `mode_id`.

| Event | Intended result | Observed on RC1 |
|---|---|---|
| Guest launch from Portal | Suspend the calling cabinet, use the 45-second round | Caller inactive, one guest run, original tile focused again on return |
| Guest win | One temporary effect, zero root profile awards | The 10–0 win triggered the eight-second LOOK UP! effect. Zero stamps and zero root badges |
| Standalone win | One result and one durable profile update when storage works | The 90-second 10–0 win stored one badge and one history row, present on reload |
| Restart or quit | Retire the old run before accepting another finish | The seven-step gate and separate quit test rejected late results |
| Slow play enabled during a round | Mark the result assisted even if switched back off | The 10–0 assisted win stayed in history with no badge |

A guest result can count in the current session while never changing the profile. A player who chooses the 45-second preset from the standalone card still uses the standalone route. The role determines whose progress constitutes a win. The score pair records Lion's points and ten points per Owl tag.

## Score conventions observed on the standalone routes

| Mode ID · v1 | First slot | Second slot | Example |
|---|---|---|---|
| `portal-arcade` | Stamp earned | Zero | `[1,0]` |
| `zoo-shift` | Shift points including time bonus | Shared points for the tested team shifts, otherwise zero | `[815,815]` |
| `game-mutation` | Changed rematches cleared | Zero | `[5,0]` |
| `camera-tag` | Lion points | Owl points | `[10,0]` |
| `world-anarchy` | Four-gate total | Zero | `[9090,0]` |
| `windowball` | Left score | Right score | `[5,4]` |
| `perspective-break` | Team points | Zero | `[3450,0]` |
| `director-cut` | Quick scene or Mimic points, timed edit successes, or assisted beat count | Zero for the single-score examples, nine for the edit | `[420,0]`, `[840,0]`, `[6,9]`, `[12,0]` |

## Save and replay limits

The profile journal `ndwc.c1.cosmetics.v1` holds commits, badges, cosmetics, the last twelve standalone results and the current court record. One staged write uses `ndwc.c1.pending.v1`. The host checks the last value it read and verifies writes. A visit is independent of a win. The legacy R1 keys stay separate. The game assigns one circuit frame for all eight badges and retains unrelated cosmetics.

A storage failure leaves an in-memory result playable and switches the identity scope to the current page. The sequence key `ndwc.c1.next.v1` can fail before a launch, so global uniqueness is **BLOCKED**. Two initially fresh pages both issued `e1/r1/result-r1` in a sequential browser test. The second switched to session-only play, preserved the first page's journal and restored that first result on reload. There is no cross-tab merge. Use one tab for review.

The next shared specification needs a durable identity decision, typed parent/guest state, ordered input and game events, common save patches and versioned replay checkpoints. The proposed `GamePlugin`, `InputAction`, `GameEvent`, `SavePatch`, `ReplayRecord`, `SceneFrame` and asset-catalog contracts in `work/reference/design/` remain design inputs. The observed Windowball simulation comparison and Studio presentation replays have narrower scope. The optional 3D path and a queued Windowball side rally remain open.
