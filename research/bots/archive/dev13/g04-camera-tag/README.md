# G04 Camera Tag Stage B study

This dependency-free simulator uses the native Camera Tag round and 60 Hz tick helpers from the pinned B source, `dist/dev13/source/src/games/camera-tag/index.html`, SHA-256 `74b3f07aba9ae8cd442e5c5aa1cfbea2ef808e7f4430f62d9331134e6bf1c910`. It also loads B's inline Shutters composition reducer and deadline policy. Evaluation is Classic Runner versus the native CPU Owl on the two authored rooms. No camera, browser, device, or product controls are used.

## Run

```sh
node research/bots/g04-camera-tag/study.js
node --test research/bots/g04-camera-tag/port.test.js
```

The wrapper exposes a frozen public observation and legal mask. A decision is one source 60 Hz tick; `start` and the 180-tick countdown are explicit. Terminal result occurs at the native deadline. Training records a 6000-frame cap as truncation. Held-out evaluation uses native outcome, score, gate, lap, and tag fields; training reward is separately shaped from normalized public waypoint progress, source score change, gate completion, and the terminal result.

## Policy comparison

The study trains three tabular Q runs for three complete 6000-frame episodes each, on room 0. Each run uses independent seeded exploration. Public route-script behavior supplies 85% of the training actions and Q exploration supplies the remainder. Evaluation freezes each learned table and runs on room 1, alongside the source route script and uniform legal actions. The learner state contains the sign and distance bin to the next waypoint returned by the native route helper, plus dash readiness. It does not contain the room index or hidden simulator data. This tests a learned low-level action mapping over the native route feature, not route planning learned from scratch.

The evaluation is small and deterministic. Policy seeds do not vary game initial conditions. Win-rate intervals use Wilson 95% bounds and should not be read as confidence over a broad population of maps. Training tables, per-episode rows, terminal failures, and timing are recorded in `report.json`, `evaluation.csv`, and `held-out-failures.csv`.

The learned controller did not clear the held-out room under this budget; its repeated failure is preserved as a negative result. The scripted policy clears, and uniform random does not. The local tests cover native source pinning, legal action use, finite deterministic observations, fixed-tick stepping, and state-hash trace replay. Independent QA replay, Shutters challenge behavior, Director/duo roles, browser lifecycle, and full-circuit behavior remain outside this study.
