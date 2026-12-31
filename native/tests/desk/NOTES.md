# Desk browser component

`native/project/studio/desk.gd` is a standalone Godot 4.5.1 `Control`. It provides `configure`, deterministic `seek`, normalized pointer `act`, `key_action`, `description`, `snapshot`, and `launch_requested(mode)` for the eight mode IDs. Fonts use `FontFile.load_dynamic_font`. Approved Studio R1 JPG plates are loaded from `res://plates/<actor>.jpg` with direct byte reads and resized into a 15-entry LRU thumbnail cache capped at 320 × 240. The cache is released when the control exits.

The fictional offline browser has 15 animal specific desks, a Review tab, and an eight-game Arcade tab. Individual Studio views include Lion’s two research/review panes, Cat’s eye-marked review cards, Wolf’s featured preview dashboard, Frog’s mail list, Eagle’s proposal columns, Owl’s roster, and Bat’s nine photo tiles. Other local pages keep the existing varied phone, call, gallery, and paper layouts. No live feeds or external sites are connected.

## Verification

The private review project at `private/dec31/atelier/desk-rich/project` uses a working copy of the desk script and QA driver, plus symlinks to the approved plates and fonts. Room and feed references copied from `private/dec31/proofs/round1/` are in `private/dec31/atelier/desk-rich/captures/room_feed/`. Rendered desk outputs are in `private/dec31/atelier/desk-rich/output/`.

Headless API and interaction check:

```sh
umask 077
local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot \
  --headless --path private/dec31/atelier/desk-rich/project --script res://desk_check.gd -- \
  --out "$PWD"/private/dec31/atelier/desk-rich/output
```

Rendered local check and captures:

```sh
umask 077
local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot \
  --path private/dec31/atelier/desk-rich/project --script res://desk_check.gd -- \
  --out "$PWD"/private/dec31/atelier/desk-rich/output
```

Both commands passed with Godot 4.5.1 and the local Metal Compatibility renderer. Checks cover all 15 plate loads and thumbnail bounds, cache release/reload, both orientations, the three browser tabs, custom page selections, mobile mail navigation, Bat’s 3 × 3 gallery, all eight exact game IDs, and pointer and keyboard launches.

These checks do not qualify a hosted native application, screen-reader behavior, projection calibration, or host signal routing. The runtime host remains responsible for forwarding pointer/keyboard input and connecting `launch_requested`.
