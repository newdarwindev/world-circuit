# WCSource texture harness

`harness.py` exercises only the source-texture component in an offline browser. It builds known local canvas fixtures for each whitelisted canvas mode, checks aspect-safe 640×360 output, current mode labels, monotonic versions, pixel composition, hidden-surface fallback, reduced-motion determinism, and destruction. It also mounts each original local game page read-only and checks its actual designated canvas when visible. Zoo Shift and Director’s Cut use `WCScene.make()` shots to exercise clearly labelled telemetry diagrams. These checks are not game-play or product-qualification evidence.

Run through the shared local browser slot from the project root, using a fresh output directory:

```sh
umask 077 && python3 -B tools/browser_slot.py python3 -B -u tests/studio/sources/harness.py --out tests/studio/sources/results/run01
```

The output is `harness.json`; the report records the source and scene hashes, browser version, test cases, and status. The harness uses stock Chrome, an offline context, and the fitted-window method. No game frame state, private UI text, external canvas, storage, or network is used.

`results/run04/harness.json` passed all 17 cases: six game-canvas fixtures, two telemetry diagrams, hidden-surface fallback, and read-only selector/classification checks on all eight original local game pages. Checks covered 640×360 dimensions, composited fixture pixels, version increments, action/title labels, reduced-motion repeatability, and destroy/release behavior. `results/run01/harness.json` is retained as the first attempt; its two diagram cases failed only because the harness expected hyphenated mode IDs inside human-readable title labels. The expectation was corrected, not the source or prior report; run02 passed against that revision. The final safe-field lookup revision passed in run03, and the actual-game-page cases were added for run04.
