# World Circuit RC2 · stage A

Private offline playtest · 30 December 2026 UTC. Open **PLAYTEST.html** for the illustrated guide.

## Scope

This checkpoint retains the RC1 game register and three sealed reference builds. Only Camera Tag changes its game rules in this stage. All eight modes use the common fixed-step browser driver, recording and result boundary. The seven other game sources are the exact split sources verified from RC1. Their runtime integration is new.

## What the baseline established

All 599 entries matched the owner kit. The RC1 reports contain 29 browser passes in the first run, two timeouts and two later successful repeats, for 31 distinct cases. The 30 historical source and simulation groups also checked out. None of those counts is reused as this build's pass total.

## What changed

Each launch now has a random page prefix plus an incrementing run counter. Restart retains its entry and seed. Accepted standalone results are immutable rows keyed by the attempt and its facts. Each tab derives achievements from the set of results. A fresh reset generation fences late writes, then retires old, intact rows. A loss, assist or replay cannot earn a badge. A guest can affect its caller but cannot earn a second root reward.

The eight modes share a 60 Hz simulation clock, a bounded input log and replay checks for timing, score, event order and sampled game state. The game remains playable if storage refuses a write. A session-only warning distinguishes that situation. Local file storage behavior depends on the browser and exact file location. Keep the previous file and profile. A copied file may have a separate store.

## Verified play

The integrated desktop run used ordinary browser controls in one fresh offline Chrome profile. A script operated both seats. After reload the history, eight badges and circuit frame were present. Every recording produced the saved outcome. The harness compared history, revision, badges, cosmetics, result count, court and write count before and after playback. The RC2 evidence includes redacted tracks and checksums. It omits the full state samples and the before and after snapshots for a separate recomputation. Later handoffs capture those too.

| Door | Visible win | Matched checkpoints |
|---|---|---:|
| Portal Arcade | Frogfall, one stamp | 2 |
| Director's Cut | 450 points, timed gestures | 4 |
| Perspective Break | 3,450 points, five rooms | 4 |
| Zoo Shift | Hot Potato Pipeline, 1,875 points | 6 |
| Game Mutation | Lantern Relay, five clears | 6 |
| Windowball | 5–4 | 8 |
| Camera Tag | 10–0, two scripted seats | 20 |
| Floor Is Lava | Four gates, 8,975 points | 18 |

For Camera Tag, the two-player script pointed the camera away. The lifecycle check separately ran the 45-second Portal guest and two standalone rounds on real timers. The driver repeated r1 and held r2 until after restart. Only r1 and r3 counted. The guest returned one effect and the standalone win earned one badge. An idle solo Runner lost twice in a separate retry run. Each retry used the same entry and a fresh run ID.

The active solo Runner used visible pixels and ordinary controls on the same isolated game source. Standard scored 141–50, Challenge 156–60, and assisted Approachable 161–30. The player camping after one gate lost in Standard. These individual trials establish attainable outcomes. They cannot establish human difficulty or compare populations. The C03 draft proposes survival on timeout. Here Classic retains a gate minimum for Standard and Challenge solo play. The separate Shutters rules follow at stage B.

## Recovery and negative evidence

Two real RC1 tabs reused result identity and lost the second saved win. In this build three pairs of near-simultaneous wins were 11, 6 and 11 milliseconds apart on one local clock. Both tabs reloaded with the same six journal rows and one Portal badge. The sequential probe also exercised cancel and reset. Truncated writes, quota errors and silent refusal used local test doubles. The gameplay used ordinary controls.

Five earlier save and reset cases failed. The suite now checks repeated messages after a route change, reset races and unrelated data. An earlier Windowball recording missed its untrusted test-driver selection. A keyboard selection reached the recorder and the match replayed. An early Lava run missed a landing, and another test rejected a legitimate combined 85-point gain. The final check uses separate shard and enemy accounting with the visible meter. The fixed-seed jitter sweep is an isolated simulation.

## Frame timing

Headless desktop Chrome measured requestAnimationFrame intervals in Quiet Circuit practice. Repeated left and right actions had to move the visible cursor. Each trace ran a 60-second warm-up, 30 seconds idle and 60 seconds active. This is an equal-duration workload with variable action count. The 360 × 640 touch-capable configuration is an emulated viewport with keyboard actions. The full traces are retained, including the scheduling pause. Percentiles below are inclusive and in milliseconds.

| CSS size | Phase | Intervals | p50 | p95 | p99 | Over 16.667 ms | Estimated drops | Worst ms |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| 1280 × 720 | Full | 8,996 | 16.7 | 16.7 | 16.8 | 5,575 | 21 | 266.6 |
| 1280 × 720 | Active, 263 changes | 3,587 | 16.7 | 16.7 | 16.8 | 2,232 | 17 | 266.6 |
| 360 × 640 | Full | 9,024 | 16.7 | 16.7 | 16.8 | 5,613 | 0 | 16.8 |
| 360 × 640 | Active, 274 changes | 3,611 | 16.7 | 16.7 | 16.8 | 2,258 | 0 | 16.8 |

**The strict timing gate failed.** The sealed RC1 comparison used the same practice route, browser runner, durations and viewport sizes. Its first compact run timed out on an input. The repeated compact workload completed. RC1 desktop recorded 9,012 intervals, 5,594 strict misses and six estimated drops. Compact recorded 9,022 intervals, 5,622 misses and one estimated drop. Both had the same 16.7 / 16.7 / 16.8 ms percentiles as RC2. The long desktop outlier on RC2 increased estimated drops to 21. These are individual runs with different input counts, so they cannot isolate a systematic performance change.

Timestamp granularity contributes to the count over 16.667 ms. The estimates describe missing callback intervals. Compositor presentation was unmeasured. Five desktop gaps exceeded one and a half target intervals. The 66.6 ms idle gap overlapped a 51 ms task. The 266.6 ms gap in the first second of play overlapped 161 ms and 85 ms tasks. No script attribution was available for those overlaps. Their causes remain unknown. The first exploratory run used the same recorded driver digest, but the queue detected an edit before admission. The fixed-driver repeat above is the decision run.

A separate fixed-action trial used 90 right-arrow steps per build at a target spacing of 150 ms. The desktop starting canvas matched, the accessible cursor sequence matched and every action changed the canvas in both builds. RC1 recorded p50 / p95 / p99 of 16.7 / 16.8 / 16.8 ms, 495 deadline misses and two estimated drops. RC2 recorded 16.7 / 16.7 / 16.8 ms, 542 misses and three estimated drops. Callback totals differed (806 and 863). On the emulated touch viewport both builds accepted 90 moves but their initial images differed even over five repeated samples. Treat all small-screen comparisons here as descriptive. No identical-visual-state claim applies at 360 × 640.

## Scope of the checkpoint

The test record names the exact app hash, the original baseline evidence, earlier development failures and isolated fixtures. The packaged rollback is the original RC1. Keep using game-specific files for independent practice and the main file for persistent progression. Human co-op, physical gamepads, physical mobile hardware and sustained live scale are unverified. A synthetic disconnect on an earlier revision exposed an advancing clock. That interlock is a stage B task. Next come the eight depth lanes, cabinet-to-court effects, two-seat recovery, the common ballot and broader replay evidence.
