# Bridge regression checks

Run from the repository root through the shared browser slot:

```sh
python3 tools/browser_slot.py node native/tests/bridge/check.cjs
```

The check uses only the local release copy and an existing Chrome executable. It covers all eight visible hub routes, the release hash, save parsing/recovery, append-only badge and replay row merging, visit union, reset-epoch handling, terminal-event sanitization, focus return, restart persistence, two simultaneous bridge instances, and malformed-save preservation. Its saved-profile fixture has a schema-valid preseeded Camera Tag badge; it verifies that this badge remains visible and the patch data survives parallel saves and restart. Temporary saves are created in this directory with owner-only permissions and removed after the run.

## Capture performance

Run the bounded six-second Camera Tag comparison through the same browser slot:

```sh
python3 tools/browser_slot.py node native/tests/bridge/perf.cjs
```

The workload opens the local Camera Tag route, starts its visible chase button, and sends alternating arrow-key holds. It compares the `WC_CAPTURE=snapshot` fallback with the default CDP `Page.startScreencast` path. It checks JPEG framing and reports frame arrival intervals and sizes, plus grayscale Laplacian variance from one in-memory JPEG per run. `WC_PERF_KEEP=1` retains those two owner-only diagnostic JPEGs under the ignored `private/dec31/atelier/bridge/perf/` scratch folder.

On this macOS Chrome host, a 6-second run measured snapshot at 21.5 frames/s (p50/p95/p99 intervals 48.6/68.1/72.7 ms; JPEG p50 89,186 bytes) and screencast at 52.0 frames/s (17.0/33.8/47.4 ms; JPEG p50 126,031 bytes). Screencast's measured grayscale Laplacian variance was 13.4% higher on the captured chase scene. Over the 800 ms paused observation, snapshot emitted 16 frames and screencast 5. These are one-host bounded observations, not guarantees; the stream is enabled by default because this workload showed materially lower latency and higher measured edge energy. `WC_CAPTURE=snapshot` remains available for the tested fallback. No 60 fps game simulation or display rate is promised.

## Compatibility

- Node.js 20 or newer; `playwright-core` 1.66.1 is pinned by `native/bridge/package-lock.json` and installed with `npm ci --ignore-scripts` from `native/bridge`.
- Chrome or Chromium must already be installed. The macOS Google Chrome path was exercised in this workspace. Set `CHROMIUM` to the executable path on other hosts, including Strix Linux; Linux execution was not available for this check.
- Each process uses a fresh, isolated headless context at 1200×720. `WC_SAVE_DIR` selects a local directory shared by instances. A local filesystem with atomic rename and exclusive file creation is required for concurrent writes; network filesystems are outside the tested contract.
- Capture uses a private CDP screencast session attached only to the bridge's fixed local game page. Frames are emitted immediately as JPEG records with no image backlog. Snapshot mode or a stalled/unavailable screencast stream uses the bounded screenshot fallback.
- The binary record framing remains little-endian uint32 length (including the one-byte tag), followed by `J` plus JPEG or `S` plus UTF-8 JSON. Status fields are additive: `round`, `outcome`, `assisted`, `lastReward`, `focusId`, `save`, `error`, and `lastCommand`. Scores and outcomes are surfaced only after the local game sends its approved completion message. No 60 fps simulation or display rate is promised.
