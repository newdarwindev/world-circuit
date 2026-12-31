# Stage F Portal Arcade qualification

## Scope and runner

This is an offline Playwright browser qualification for the sealed hub composition. It exercises the Portal child frame through normal visible controls, enters Camera Tag through the guest route, observes an authored Camera Tag outcome, runs the natural Windowball side rally from a live cabinet, returns to that cabinet, and checks cabinet win/retry plus hub re-entry. Each of the four Portal toys gets a visible practice clear; Quiet Circuit also gets its authored six-turn failure followed by retry.

Run one browser job through the project slot wrapper:

```sh
umask 077
python3 -B tools/browser_slot.py python3 -B tests/qualification/portal/driver.py \
  --app dist/dev25/World-Circuit.html --out tests/qualification/portal/evidence/rc5-runN
```

Use a fresh `rc5-runN` output directory for each attempt. The driver refuses to replace a prior summary. It pins the input SHA-256, records browser/version, viewport, network requests and page/console errors, keeps a JSON outcome report, and captures screenshots at visible win, failure and route states. Playwright contexts are offline; game clocks and controls are not injected or accelerated. No browser storage is modified by the test.

## RC5 qualification record

- Target: `dist/dev25/World-Circuit.html`
- Required SHA-256: `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`
- Run evidence directories are retained under `evidence/rc5-run1/` through the final qualification attempt.
- Earlier failed runs are retained, not product results: run 1 passed a Page object to legacy helpers that require frame-scoped locators; run 2 tried to re-enter Portal while its child was active; run 3 found a missing output-path binding; run 4 exposed Camera Tag's host auto-resume/detach behavior; run 5 assumed the hub venue card was visible after returning from a guest; run 7 confirmed guest replay cache presence but initially treated its lack of a visible Watch control as a failure.
- `evidence/rc5-run9/portal-qualification.json` is the final pass. It queues Windowball from a paused Portal guest, confirms the rally after returning to Portal, reaches its natural 30-second draw, resumes Portal, runs a second guest Camera Tag attempt to its actual terminal, then wins and retries the cabinet, watches a matched replay, and re-enters Portal from the hub.
- Run 9 used offline stock Chrome `159.0.8154.113`, a fitted `1350×900` CSS viewport, zero network requests, zero page errors and zero console errors. RC5's SHA-256 remained `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`.
- The actual Camera Tag result was a guest-route loss, reason `round-complete`, score `[176,0]`. It returned the player to Portal and was recorded in the hub snapshot. The hub retained a replay cache entry for the guest result, but exposed no visible replay control in Match history; this limitation is captured in `evidence/rc5-run9/camera-guest-replay-control-unavailable.png`.
- The standalone Portal cabinet replay was exposed and matched: `status=matched`, three replay checks, with result history unchanged. The Windowball side-rally draw ended at `0–0` after its natural 30-second round. The cabinet then cleared twice (initial win and Retry win) and re-entered from the hub.
- Successful qualification used offline stock Chrome `159.0.8154.113`, fitted `1350×900` CSS viewport, zero network requests, zero page errors and zero console errors.
- Interpret any final report literally. A failed assertion is a qualification defect or harness limitation and is not rewritten into a pass.

## Limits

Camera Tag is browser-simulated gameplay; it does not use a physical camera, device or person. Windowball uses the visible game and its authored real-time round. Browser evidence does not establish physical-device behavior or accessibility conformance. Practice wins do not create cabinet ledger results. Cabinet and rally result assertions use the visible hub snapshot as a read-only observation.
