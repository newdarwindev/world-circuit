# Camera Tag Shutters composition draft

This is an optional Shutters competition mode in Camera Tag. Classic remains the
default with its Stage A scoring and gate rules. Shutters uses one midpoint
game-space obstacle. Its open and closed states alternate every 120 ticks, with
a visible 30-tick warning. Guest/full keep the existing 45/90-second durations.
In Shutters, Guest ends when Owl reaches 2 captures or Lion reaches 3 gates;
Full ends at 3 captures or 5 gates. Lion wins by surviving the timeout, even at
0–0. A same-tick winning gate takes priority over Owl’s final capture. The
rectangle is rendered as distinct open, closed, and warning states.

Design provenance: `private/text/13-ND-WC01-Gameplay-Review.txt` describes
G04's 90-tick continuous sight hold, 120-tick capture immunity, alternating
120-tick shutter states and same-tick final-gate priority (pp. 7 and 13).
`private/text/04-ND-GAME04-Camera-Tag-R1.txt` describes the room and 3-anchor
controls, plus a runner-operated adjacent shutter held closed for one second
with a three-second reuse wait (pp. 3–5). The Stage A source has no shutters.
The integrated opt-in follows the alternating schedule and challenge goals from
the Gameplay Review, with voluntary focus and a telegraphed mount snap. It does
not implement the R1 runner-operated close/reuse action. That mechanic and the
warning interval/geometry remain a different proposal interpretation.

`composition.js` has no DOM, canvas, clock, random, network, camera, microphone,
or score dependency. Its byte-identical body is embedded in `index.html` for
standalone use, with the marked script seam. Node tests import the reusable
module directly. The core API is:

- `create({ preset, anchors, shutters? })` creates deterministic composition
  state. Three stable host anchors are required. Omitted shutters use the
  midpoint fixture in `defaultShutters`.
- `step(state, { focusHeld, snapPressed })` advances one 60 Hz composition tick
  and returns a read-only view. A held focus action is voluntary. A snap cycles
  one of three anchors, clears focus, requests a host lock reset and waits 18
  ticks before focus can resume.
- `view(state)` returns the closed shutter rectangles for the host's shared
  movement and line-of-sight geometry, plus open/closed/warning status and
  countdowns. It does not decide visibility or award captures; the host's one
  sight judge must consume these rectangles alongside ordinary room furniture.
- `deadlinePolicy(...)` reports whether a final endpoint on the last tick
  or Shutters winning gate suppresses a simultaneous capture.
- `challengeOutcome(...)` and `roundOutcome(...)` apply the opt-in immediate
  capture/gate wins and survival timeout, while keeping Classic's score and
  gate-floor rules unchanged.
- `snapshot(...)` and `restore(...)` preserve the full versioned composition
  tick, goals, shutter schedule, mount, held focus and settle state for replay
  observers.

Classic Stage A Standard, Local 2P, Approach/75% assist, and default play remain
available. The source has an opt-in setup choice, touch/keyboard focus and snap
controls, and shared closed-shutter collision/occlusion. The original
`frame(s)` sight judge remains the only capture judge. Shutters reuses v1 result
transport and does not change assist policy. `WCGame.observe` includes the
composition snapshot and full game state for deterministic replay comparison.
Human balance, geometry reachability, warning readability and timed solo CPU
behavior still need owner review.

## Test result

Run `node tests/camera-tag/compose/test.js`. The synthetic local test exercises
C01 wall reset and fresh 90-tick focus, C02 same-tick gate priority, C03 exact
Guest/Full expiry, C04 120-tick immunity/one-result behavior, dynamic shutter
occlusion, warning timing, snap reset/settle, and complete composition
snapshot/restore. C03's original source fixture expects a scoreless Classic
timeout to award Runner; the Stage A approved rule remains a 0–0 draw. Shutters
implements the fixture's runner-survival timeout separately. Results are in
`test-result.json` and pins in `pins.json`.

The offline Chrome natural run in `natural-built.json` used the built RC2
standalone with the WCConfig shared runtime, visible menu selections, keyboard
movement and a screenshot-guided route. The Director focus/snap controls were
also checked through the visible UI. Lion reached 3/3 Guest gates and won at
0:34 with 1/2 captures. It recorded zero network requests or page errors.
Screenshots: `natural-built-controls.png`, `natural-built-canvas.png`, and
`natural-built-terminal.png`. The earlier `natural.json` is a preserved pilot
from before the inline module was refreshed; its `undefined` goal counters are
not acceptance evidence. `build-proof.json` records the successful builder
composition, and `pins.json` pins the Stage A input, integrated source, module,
and built standalone artifact.
