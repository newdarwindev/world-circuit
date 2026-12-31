# Camera Tag · Stage A

Local evidence for the G04 source change in `src/games/camera-tag/index.html`.
The architecture fixture seed is **106**. The stage uses `camera-tag@v1`; the
handoff identity rule is `e-<32 lowercase hex>-<positive counter>` and
`r-<same nonce>-<positive counter>`. Numeric `e1/r1` identities remain accepted
for an older host. A retry must preserve the entry and nonce and increase only
the run counter.

## Source comparison

Proposals reviewed: `04-ND-GAME04-Camera-Tag-R1.txt`,
`06-AniAgents-World-Circuit-Proposal-06.txt`, and
`13-ND-WC01-Gameplay-Review.txt`.

The frozen browser source is a compact 1v1 game with a solo CPU fill-in, two
rooms, a 45-second guest preset, a 90-second full preset, two guest gates, a
route endpoint, one guest camera mount, three full-round mounts, fixed furniture
occlusion, 3-second launch shield, 2-second camera recovery, score-normalized
timeouts, and a 75% speed assist. It has no shutters, no second runner, no
user-facing CPU difficulty, and no timeout gate floor. Its sight lock was 0.8
seconds at a 120 Hz fixed step.

The gameplay review instead describes 60 Hz, a 90-tick continuous sight lock,
120 ticks of capture immunity, a 3-gate standalone / 2-gate guest route goal,
and runner timeout wins by survival. The proposal describes a 0.8-second lock,
3-second capture immunity, multiple runners, and a one-anchor guest Window
Sprint. These are draft conflicts, not browser-observed behavior. The Stage A
source now uses 60 Hz, the fixture's 90-tick lock and 120-tick capture immunity,
while retaining the 3-second spawn shield. Approach preserves the current
score-or-survival timeout rule; Standard requires two gates and Challenge three
before Runner can qualify at timeout. A last-tick final route endpoint takes
priority over capture when the route floor is met. Full route rotation and the
guest's fixed mount remain unchanged.

## Difficulty and feedback

Approachable / Standard / Challenge change only the CPU role. Standard is the
default. At timeout, Standard displays and enforces a two-gate Runner objective;
Challenge uses three gates. The visible result still shows raw scores, normalized
percentages, gates, laps, tags, and escapes, and explains a missed route goal.
Approachable is marked assisted; the 75% speed toggle remains sticky as before.
Local 2P disables CPU choice and keeps the former score-only resolution.

The 60 Hz source clock and 90-tick sight rule are designed for the G04 fixtures.
The C03 no-gate timeout Runner win is retained only in Approachable; Standard and
Challenge intentionally differ to remove the known one-gate-and-camp win.
The C02 simultaneous-final-gate rule is implemented as a final-endpoint timeout
priority, subject to the selected gate floor. A browser fixture cannot insert an
occluder or set a tick directly without becoming a synthetic state test, so those
mechanics need a separate approved deterministic test seam.

## Verification to record

Run browser checks only through `python3 -B tools/browser_slot.py python3 -B
tests/camera-tag/<driver>.py`. Use offline contexts, fitted native windows, one
ordinary Chrome process at a time, and real visible keyboard/pointer controls.
Do not invoke page evaluation to read game-private state or change the clock,
scores, physics, or result payload. Record the exact tested source SHA-256,
browser version, preset, difficulty, role, elapsed clock, result text, HTTP
request count, page errors, and screenshots. Report natural play separately from
message-contract tests.

## Stage A verification

Source SHA-256 for the browser runs below: `753a4275d5b20f36962e7e1113f79216e37808e95011ef9193aab874d76bbc56`.
All completed runs used Chrome 159.0.8154.113, fitted 1350×900 content in a
1070px native window, offline contexts, and zero HTTP requests or page errors.

- `smoke.json`: all three choices and their visible goal copy loaded; short
  ordinary input confirmed gameplay starts. This is UI smoke evidence.
- `standard-camp.json`: Runner scored one gate (10/140, 7%), then stayed in
  cover for the remainder. Owl scored 0/60. At timeout Standard correctly
  awarded Owl because the Runner had not met the 2-gate floor. Screenshot pair
  `standard-camp-canvas.png` and `standard-camp-terminal.png`.
- `standard-active-final.json`: active visible route play won 141/140 (101%) to
  50/60 (83%), with 8 gates, 4 laps, 5 tags, and 3 escapes; Standard goal met.
- `challenge-active.json`: active visible route play won 156/140 (111%) to
  60/60 (100%), with 10 gates, 4 laps, 6 tags, and 3 escapes; Challenge goal
  met.
- `approachable-active.json`: active visible route play won 161/140 (115%) to
  30/60 (50%), with 9 gates, 4 laps, 3 tags, and 3 escapes. No Approach gate
  floor applied.

The natural driver now checks the visible terminal again immediately before a
dash input. One pilot kept playing after its first round because a dash reached
the focused “Play again” control in the narrow interval after timeout; that
harness issue was corrected, and the completed active-route records above are
the resulting runs. Two attempts to run `retry_identity.py` ended with Chrome
closing its page during `page.set_content` before gameplay began. They yielded
no identity or finish result, so opaque retry delivery remains unverified by this
local real-round harness. No game state was synthesized and the source stayed at
the recorded SHA throughout.
