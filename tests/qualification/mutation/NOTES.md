# Stage F · Game Mutation browser qualification

## Scope

The driver opens the assembled hub artifact at `dist/dev25/World-Circuit.html` in offline Chrome and uses the hub venue button, child game buttons, game action controls, arrow buttons, ballots, and result choices. It does not install hooks, alter game state, set the game clock, or call game internals. State checks read visible game labels and feedback. A fitted 1350 × 900 browser window is recorded.

Pinned artifact SHA-256: `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`.

## Run

From the repository root, with the local browser slot available:

```sh
umask 077
python3 -B tools/browser_slot.py python3 -B tests/qualification/mutation/driver.py \
  --app dist/dev25/World-Circuit.html \
  --out tests/qualification/mutation/evidence/<new-run-name>
```

The output directory must not already exist. It contains a persistent `report.json` and screenshots for completed baseline/changed game states; incomplete runs keep partial reports and failure screenshots. Run with the stock local Playwright and Chrome through `tools/browser_slot.py` only.

## Coverage in the driver

- Baseline and one changed-rule clear in all four games, selected and played through visible controls.
- Parcel Pinball practice, undo and baseline replay, abstain and vote-again, followed by a five-patch series and saved replay check through hub Match history.
- Stack Garden natural timeout and retry with its regular round clock.
- Offline request and uncaught page-error checks.

## Prior attempts

`evidence-run1` through `evidence-run9` are retained. They are incomplete, not qualification passes. Their corrections were limited to the driver: regex assertion syntax, frame locator wait handling, dynamically reading parcel shapes, scoping the modal Start button, using the hub's host-level Back button, reading the visible lamp shape token, and modeling Bridge Parade as a sequence of lane steps per crossing. Run 8's partial report documents successful baseline and changed clears for Parcel Pinball and Lantern Relay. Run 9 reproduced those clears and captured `bridge-parade-failure.png`; the Bridge helper clicked again during the game's seven-tick input lock. The driver now waits 180 ms between visible Bridge actions, but that correction has not been browser-verified. No product defect was established and no production code was edited.

## Qualification status

The updated driver parses successfully and the app SHA matches the pin. The final browser-slot job was cancelled while queued when the owner reprioritized core work. The latest driver additions for all five changed Parcel rounds, saved replay, and timeout/retry are therefore unverified. Evidence from earlier runs is partial and must not be described as a qualification pass. A future pass would establish behavior only in the pinned assembled artifact, offline stock Chrome, one viewport, and the visible-control paths recorded by the report; it would not qualify physical controllers, assistive technology, other browser engines, or arbitrary rule-card combinations.
