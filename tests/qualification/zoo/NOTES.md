# Zoo Shift integrated qualification

Run from the repository root with the local browser slot:

```sh
umask 077
python3 -B tools/browser_slot.py python3 -B tests/qualification/zoo/driver.py \
  --app dist/dev25/World-Circuit.html \
  --out tests/qualification/zoo/evidence/rc5
```

The driver takes `--app` and `--out`, uses a fresh offline Playwright context and stock Chrome, and exercises the integrated hub through visible buttons and normal keyboard input. It does not call game test hooks, set game clocks, or alter game code. Reuse it against a later candidate by changing those paths.

## Pin and scope

The intended RC5 artifact is `dist/dev25/World-Circuit.html`, SHA-256 `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`. Approved Zoo Shift activities are Hot Potato Pipeline, Desk Raid, Signal Jam, and Deadline Duel.

The qualification route starts a two-player full shift, clears Pipeline and Raid, deliberately misses three Signal Jam symbols, retries Signal Jam, clears the remaining activities, checks the host result and saved history after reload, and watches the saved replay. Because the retry disqualifies a perfect ribbon by design, the expected terminal is “Shift complete!” with no ribbon.

## Current evidence state

`evidence/qualification.json` is the initial harness failure from the provided integration driver: Playwright `Frame` has no `keyboard` property. `evidence/run02/` and `evidence/run03/` preserve subsequent test-run failures. `evidence/run04/` was manually interrupted after an unbounded probe loop; do not interpret it as product evidence. `evidence/run05/qualification.json` records that the integrated 15-delivery Pipeline cleared and that the Desk Raid clock was 60 seconds at start and 59 seconds after visible station interactions, then the test could not verify P2's ordered parts before the retry budget. This is an incomplete qualification, not a release pass.

Do not treat the apparent P2 input symptom as a confirmed game defect until a bounded replay records the plan text before and after each click. Queued follow-up runs `run06` and `run07` were cancelled before launching; no additional browser evidence was created.
