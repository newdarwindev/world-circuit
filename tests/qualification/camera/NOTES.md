# Camera Tag Standard qualification

## Driver and intended coverage

`driver.py --app <path> --out <new-directory>` targets a supplied integrated World Circuit HTML. It records that file's SHA-256 on each run and accepts a later, different F-build digest. For the RC5 run, the expected sealed artifact is `dist/dev25/World-Circuit.html`, SHA-256 `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`.

The bounded script is designed to play three Guest / 45-second Standard CPU Runner-vs-Director rounds with public setup, keyboard controls, screenshots, and HUD observations: Classic route play, a Classic one-gate stop after page reload, then Shutters route play after another reload. The route controller follows the visible canvas and gate labels with arrow keys and Space; the stop case releases all movement after the first visible gate. It does not write game or browser state. Evidence captures visible score, gates/laps, tags/escapes, CPU sight signal, lock value, shutter status, setup, terminal, and screenshots. It does not read frame globals or browser storage.

After each of the first two rounds the page reloads and the next round is launched from the ordinary setup UI. This is replaying the game after reload; it does **not** exercise a saved-film replay through the World Circuit hub. Separate qualification lanes cover focused lifecycle and local-duo/guest flows.

## Run command

From the project root, the requested browser command is:

```sh
umask 077 && /usr/bin/caffeinate -i python3 -B tools/browser_slot.py python3 -B -u tests/qualification/camera/driver.py --app dist/dev25/World-Circuit.html --out tests/qualification/camera/results/run01
```

Use a new output directory for every later attempt. Browser execution uses the offline Playwright context, stock local Chrome, and fitted-window method. Each round has a 74-second browser-time bound. The report is `qualification.json`; screenshots are next to it.

## Run status and limits

The driver syntax was checked locally. The requested browser command entered `browser_slot.py` but stayed queued behind existing browser work for more than two minutes. On owner reprioritization to core integration, only this queued process was interrupted before the driver or browser launched. No gameplay or replay result was recorded; there are no result screenshots. Actual win/loss, CPU pursuit, shutter timing, score/gate/tag behavior, browser errors, and reload behavior remain unqualified by this lane.

The expected outcome assertions are Classic Lion win, Classic Owl win after reload, and Shutters Lion win after reload. The one-gate stop may resolve through capture or the Standard timeout gate floor; the report retains visible terminal text and score detail. Scripted arrow-key inputs are browser UI controls, not human or physical-device evidence.
