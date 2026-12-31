# Integrated Director’s Cut qualification

`qualify.py` runs the sealed integrated World Circuit app through the shared browser slot. It creates a fresh offline Playwright context and uses visible browser clicks, observed cues, and the app’s natural RAF timers. It does not rewrite the app, inject game state, replace clocks, or synthesize outcomes.

The default app pin is `dist/dev25/World-Circuit.html`, SHA-256 `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`. The run evidence is kept in a new output directory and includes the app digest, browser version, hub terminal result rows, replay frame observations, and screenshots.

Coverage:

- Ordinary Monster Mimic 3 + 4 + 5 memory win with each move copied after its visible demonstration, followed by reload and hub saved replay.
- A visible wrong response loss, then the same pattern retried to a 3 + 4 + 5 win.
- The selected three-shot edit left untouched for its full 60-second timeline, observing all nine visible checks and the natural 0/9 loss, then saved replay through the hub.
- Optional beat take completed on visible beat windows, attached to the three-shot edit, and nine visible checks completed to 9/9; its saved replay is also observed.

Run from the project root, using a new empty `--out` directory for every run:

```sh
umask 077 && python3 -B tools/browser_slot.py python3 -B tests/qualification/director/qualify.py --app dist/dev25/World-Circuit.html --out tests/qualification/director/evidence-rc5-followup-unique
```

For a proposed RC7, provide its exact app path, a new output directory, and the reviewed SHA-256:

```sh
umask 077 && python3 -B tools/browser_slot.py python3 -B tests/qualification/director/qualify.py --app <path-to-rc7-html> --out tests/qualification/director/evidence-rc7-<unique-run> --expected-sha <rc7-sha256>
```

The run does not establish physical-device behavior, hardware input, sustained performance, or platform coverage outside the local stock Chrome browser.

## Current run status · 31 Dec 2026

RC5 SHA-256 was verified and the first browser attempt reached a natural 3 + 4 + 5 Mimic win and opened the saved replay. The driver then stopped because that Mimic replay has 12 frames while the reference helper assumed nine. The replay helper now accepts a frame count and the Mimic case requests 12. The full rerun was canceled while waiting in the browser slot after the lead reprioritized work to core. Do not treat this lane as passed yet.

Partial captured evidence is in `evidence-rc5-20261231T0920Z/` (`mimic-3-4-5-win.png`, `replay-matched-r-d69f66.png`). It records the observed UI only; no terminal JSON was written. The earlier empty attempt directory is retained at `evidence-rc5-20261231T0918Z/`. No app code or prior evidence was changed.
