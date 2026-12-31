# Stage F Perspective Break UI check

`driver.py` is a portable Playwright driver for the assembled World Circuit page. It accepts an app path and a fresh output directory:

```sh
umask 077
/usr/bin/caffeinate -i python3 -B tools/browser_slot.py python3 -B -u tests/qualification/perspective/driver.py --app dist/dev25/World-Circuit.html --out tests/qualification/perspective/results/run01
```

It launches the stock Chrome binary selected by `tests/hub/common.py`, uses an offline context and the fitted-window helper, and records the app digest, browser, geometry, visible UI findings and screenshots. The app path is an argument, so later builds can be checked without editing the driver. It rejects an existing `results.json` output.

The planned natural-control path covers the longer and shorter camera rotations to the same visible target, a bridge GRACE expiry and checkpoint recovery, the ordinary Retry control, a room clear and role swap, proof that the swapped seats have separate camera/traveller controls, pause with the current bridge frozen, and resume to clear the next room. Reads are limited to visible UI text and screenshots. It does not read game snapshots or inject clocks, state, storage or actions.

The requested run was queued through `browser_slot.py` and did not obtain a slot after about three minutes. The owner then changed priority to core integration and directed cancellation of this queued browser job. I canceled only that queued process; it had not opened Chrome or written a result. No browser gameplay was performed and no result is claimed. The requested RC5 app currently hashes to `37d31518f550594b52932af833c44313955a21691c2dfc2f455ac3f5deff8346`.

Coverage is deliberately bounded: the driver tests a grace-window setback/recovery, not a terminal three-timeout run loss. The existing release-lap suite separately covers all five winning rooms, the role-swapped route and replay. Browser rendering beyond the saved screenshots and physical input timing remain unmeasured.
