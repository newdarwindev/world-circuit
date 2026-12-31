# Stage F Windowball browser qualification

## Run

From the project root, create a fresh output directory for each attempt and run only through the browser slot:

```sh
umask 077; /usr/bin/caffeinate -i python3 -B tools/browser_slot.py python3 -B -u tests/qualification/windowball/driver.py --app dist/dev25/World-Circuit.html --out tests/qualification/windowball/results/run01
```

The output directory must not already contain `stage-f-windowball.json`. The shared session records the actual app SHA-256 in every report and does not gate on a digest, so the same driver can be used later with another candidate unchanged. The requested RC5 candidate is `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`.

## Evidence scope

The driver starts from the hub's normal UI, enters Windowball, selects Circuit and two seats using standard select/keyboard controls, and observes the game's readout. It verifies one actual cross-world transfer changes venue while retaining the same ball ID. It uses real keyboard input for both local seats while playing at the native rate, waits a bounded real-time interval for a natural terminal, and checks the matching saved hub result. It then reloads and asks the existing replay UI to match the saved run. It never writes storage, game state, clocks, action queues, or replay state. Screenshots and the JSON report are written only to the requested output directory.

The controller uses read-only readout telemetry to aim its two real keyboard seats. This is a browser automation input test, not human play or physical-device evidence. Existing evidence and details about the reducer are in `tests/windowball/NOTES.md`; this Stage F driver does not modify that suite or production files.

## Run 01 result

`results/run01/stage-f-windowball.json` passed against SHA-256 `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`. Starting at Canopy, the live run transferred to Mirror at tick 56 with the same ball ID. It ended naturally at tick 9000 with 12 transfers and a 0–0 draw. The hub saved one standalone Windowball result, reload retained its history and replay clip, and replay matched across 32 checkpoints. No network requests, page errors, or console errors were recorded.

The result covers one automated two-seat draw at the candidate's native rate. It does not establish human play, physical input behavior, a winning or losing run, or broader device coverage.
