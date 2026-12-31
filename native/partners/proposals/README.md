# World Circuit proposal review desk

The catalog is limited to the eight original game modes in `src/games/`. Its titles match `native/project/app/catalog.gd`; each source HTML file has a pinned SHA-256. The desk checks those local source hashes at setup and on `refresh`. A changed or missing source is shown as unverified and cannot be staged until the catalog pin is deliberately reviewed and updated.

P01/P02 are fictional review-card revisions authored for this desk. They are not upstream revisions or actual release changes. Comparing them returns `verdict: "none"`. Staging writes an in-memory `fictional review action` receipt; it does not accept, merge, or release a proposal. The two receipt classes remain distinct:

- `fictional review action`: selection, comparison, or staging performed in the desk.
- `host-reported in-game state`: a caller supplied a mode/frame observation. It records `capture: "none"` and makes no gameplay-outcome or product-approval claim.

## Room integration API

Preload `res://partners/proposal_desk.gd`, create one instance, and call `setup(panel_control)`. The panel's draw callback calls `desk.paint(rect)`. Route fixed UI buttons through `desk.handle`:

```gdscript
desk.handle("select", {"id": "director-cut"})
desk.handle("compare", {"left": "P01", "right": "P02"})
desk.handle("stage", {"revision": "P02"})
```

After the room has actually entered the staged mode, the room owner may pass a compact observation:

```gdscript
desk.handle("observe", {
    "schema": "wc-proposal-observation/1",
    "mode": String(session.mode),
    "frame": int(session.instant * 60.0),
    "scene": String(session.scene),
    "event": "room-state",
})
```

Only the staged mode and a non-negative frame are required; scene/event are bounded display labels. Pass this only from the in-game room's observed state, not on proposal selection or staging. `desk.snapshot()` returns source status, selected proposal/revision, comparison, staged card, source revision history, and receipts. `desk.handle("clear-stage")` clears the current staged card while retaining session receipts. All state is in-memory for the current room session.

## Headless QA

With the existing Godot executable configured as `WC_GODOT`, run:

```sh
"$WC_GODOT" --headless --audio-driver Dummy --path native/project -s res://qa/proposal_desk.gd
```

The QA script checks all eight title/source pins, comparison labels, staging receipts, host-reported observations, rejection of mismatched mode/frame data, and receipt retention. It does not launch games or audio.
