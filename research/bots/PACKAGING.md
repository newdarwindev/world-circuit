# Stage E evidence package

This is an offline, local-only evidence bundle. Run it from the project root inside Source.zip with stock Node.js; no install, network access, browser, device, or external asset is required. `src/games/**` is the source input tree.

## Reference and source pins

The product reference is the verified sealed **World Circuit RC5 / dev25** artifact at `releases/D-RC5/World-Circuit.html`, SHA-256 `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`. The eight whole-file gameplay source pins and the G05 reducer-slice pin are in `stage-b-source-manifest.json`. Current source files match those eight pins. The checker compares the release bytes when that release file accompanies the source package; otherwise it validates the recorded product digest. The digest identifies the sealed RC5 artifact and does not claim that a source archive was reconstructed from the standalone HTML.

## What is included

- `STAGE-E-REPORT.md`: compact policy outcomes, rewards, failures, sample efficiency, and circuit results.
- `GAME-ONLY-RESULTS.json`: machine-readable 27 per-game variant/policy rows plus six circuit route/policy rows, with trial rows embedded and evidence digests attached. Reward means retain each game's native units; no cross-game score is summed.
- Per-game ports, policy code, reports, training/evaluation CSVs, Q tables, fixtures, and the G08 narrow native-VM parity record in the eight `g0*` directories.
- Current fresh circuit outputs: `circuit/ensemble-fresh-report.json` and `circuit/circuit-ensemble-fresh-{evaluation,stage-evaluation,failures}.csv`. Earlier circuit outputs remain as historical evidence and are not substituted for the current fresh run.
- `check-active-evidence.js`: one portable Node check of the active eight source pins, sealed release digest, report-declared artifact pins, and generated aggregate. It skips `archive/`.

## Reproduce and verify

From the project root:

```sh
node research/bots/check-active-evidence.js
```

This check reads active evidence and does not launch simulations. To rebuild the aggregate after changing an evaluation, run:

```sh
node research/bots/build-game-only-results.js
node research/bots/check-active-evidence.js
```

The current per-mode evidence can be reproduced with bounded local CPU using the commands in each study README. To refresh the focused G04 Shutters comparison, G08 native parity record, or fresh ensemble circuit, use the corresponding study command only when intentionally creating new evidence; these commands rewrite named outputs. The aggregate check will detect stale hashes or totals afterward.

## Interpretation limits

These are source-derived game simulators and public-observation policies. They do not demonstrate browser lifecycle, pixels, accessibility, real keyboard/camera dispatch, compositor behavior, physical timing, venue interactions, or general 60 Hz scheduling. Some ports extract/call native functions; ordinary G08 Mimic is hand-transcribed, with a separate 20-win/820-step Node VM check and three supplemental loss cases. Authored maps, routes, cue families, and venues are finite and often repeated. Q-learning uses different states, rewards, teaching, and budgets by game, and its per-game tables are frozen into an ensemble for circuit evaluation; this is not one transferable policy. Read the split and limitations in each port report before interpreting an interval or rate as generalization.

The archive directory is retained for audit history but excluded from active summary totals and the portable active-evidence check.
