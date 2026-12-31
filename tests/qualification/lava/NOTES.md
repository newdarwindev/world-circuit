# Floor Is Lava integrated qualification

`driver.py` is a reusable offline integrated driver with `--app`, `--out`, and configurable `--expected-sha256` (default: RC5). It uses the visible seed picker, visible HUD, Playwright keyboard events, the existing seed 0012 route and score observers, and the ordinary 36-second clock. Intended coverage is a natural timeout loss, visible retry, all four standard rooms / 92 jumps, host win and badge, reload, and saved replay. It does not modify game state through browser evaluation.

RC5 app preflight: `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`.

The first exclusive run stopped before gameplay because the driver incorrectly expected the game dialog to be open immediately on entry. The dialog is initially closed; this was corrected to wait for the visible Start run control. Evidence for that harness failure remains in `evidence/rc5-20261231-0920/qualification.json`. A second exclusive request was cancelled while waiting for the browser slot after priority changed to core. No loss, retry, win, reload, or replay evidence has been produced yet.

RC7 invocation example: `python3 -B tools/browser_slot.py --exclusive python3 -B tests/qualification/lava/driver.py --app <RC7-World-Circuit.html> --out <new-empty-output-directory> --expected-sha256 <RC7-SHA256>`.
