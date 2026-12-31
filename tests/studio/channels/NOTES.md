# WCChannels texture fixture

`src/studio/channels.js` installs the dependency-free, frozen `globalThis.WCChannels` API. It paints a 640×360 edge-to-edge local browser surface in the eight venue palettes from `src/art/venues.js`. The UI has four original pages: Circuit Wire, Orbit Atlas, Weather Deck, and Scoreboard. UV presses operate the tabs, route pins, story card, and page CTA; keyboard arrows and Enter navigate. `text(state)` provides the current page summary and navigation/task instructions.

The offline fixture loads the module as a local file. `capture.py` checks page/state immutability, palette variation, pointer and keyboard interactions, accessibility text, reduced motion, and local-only requests, and writes real Chrome canvas screenshots plus `report.json`.

Run from the project root. Use a fresh output directory for every run:

```sh
umask 077 && python3 -B tools/browser_slot.py python3 -B tests/studio/channels/capture.py --out tests/studio/channels/results/run-<unique>
```

This fixture tests the painter and input contract independently. It does not claim compositor integration or physical-device behavior.

## Browser verification

The latest run is `results/run05/report.json` (`PASS`). It records SHA-256 pins for the fixture and `src/studio/channels.js`, Chrome version, 15 actual canvas screenshots, zero external requests, and zero page errors. It exercised all eight venue palettes, every tab, a route selection and pin, weather CTA, ArrowRight navigation, reduced motion, and accessible page text. Screenshots from the earlier runs remain as separate evidence; `run01` is an incomplete harness attempt and has no PASS report.
