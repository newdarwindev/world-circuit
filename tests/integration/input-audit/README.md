# Static keyboard, touch and controller audit

Run from the project root:

```sh
node --test tests/integration/input-audit/input-audit.test.cjs
node tests/integration/input-audit/run.cjs
```

This is a source inspection and small local JavaScript input-model simulation only. It does not open a game, launch a browser, or claim physical-controller/accessibility qualification. `report.json` pins each game and shared input source from `dist/dev18/source` and `dist/dev19/source`; all eight game HTML files and shared input/preferences/navigation files compare byte-for-byte. The pad simulation imports the archived dev19 adapter directly.

## Per-mode findings

| Mode | Essential native keys / seats | Audit result |
| --- | --- | --- |
| G01 Portal Arcade | Arrows, Space, Z, U, X and activity digits | The left preset maps `U → Space`, changing Quiet Circuit’s undo into rotate-right. The alternate preset maps `E/S/D/F` to `W/A/S/D`, which are not in the arcade’s arrow/action vocabulary; Q still maps to Space. Keep Z/U/X activity actions native or remap per activity. |
| G02 Zoo Shift | Desk Raid P1 `A/S/Q/W/F`; P2 `U/I/J/K/L`. Deadline Duel P2 `Q/W/A/S/L/O`. | Left preset maps P2 `J/K/L/I/U` to arrows/Space and then routes them as P1. Alternate maps P1 fit `F → D` and movement `Q → Space`. Keep the activity and role-specific keys native while a two-player activity is active, or supply mode-aware keymaps. Zoo’s explicit `data-seat` button helper is a working touch pattern. |
| G03 Game Mutation | Arrows, Space, P/A/B vote, R retry | Alternate converts E/S/D/F into W/A/S/D, which this game does not use. The core actions stay native; avoid advertising the preset as equivalent for this mode. |
| G04 Camera Tag | Runner WASD/arrows/Space; Owl J/L pan, K anchor, F held focus | Core keyboard seat routing treats only J/K/L as Seat 1, so `F` focus is recorded as Seat 0. Left remap turns Owl J/L into Seat 0 ArrowLeft/Right. Alternate remap turns F focus into D runner-right. The Owl focus touch button also lacks `data-seat`; the gamepad maps K anchor but has no held-focus button. |
| G05 World Anarchy | Arrows/A/D, Space/W/Up, X/Shift, E bridge, 1/2 ballot | Alternate maps `E → W`, so bridge becomes jump. Preserve E for this mode. |
| G06 Windowball | P1 Q/E/W/S/D; P2 Comma/Period/Up/Down/Left | Seat-1 gamepad mapping is green: d-pad left/right become Comma/Period and A becomes ArrowLeft power. Alternate breaks P1 Q/E/S/D (`Q → Space`, `E → W`, `S → A`, `D → S`). The right-side touch controls lack `data-seat`, so P2 touch actions are recorded as Seat 0. |
| G07 Perspective Break | P1 A/D, W hold, S ready; P2 arrows | Keyboard arrows and P2 controller inputs route to Seat 1. Touch P2 buttons `left`, `right`, `p1primary`, and `p1secondary` lack `data-seat`, so parent records default to Seat 0 even though the child action handler addresses Seat 1. |
| G08 Director’s Cut | Action digits 1–6, P/Escape | Two-seat play alternates turns using the same action pads. The pad adapter defines only Seat 0 and digit presses are classified as Seat 0; play is possible through handoff, but P2 actions are not attributed to P2 in input records. Decide whether this is an intentional shared-seat record or bind current turn to Seat 1. |

Keys that should stay native across these snapshots: P/Escape pause, R retry/reset, text-field editing, and mode-specific interaction keys listed above. Input capture already leaves Ctrl/Meta/Alt shortcuts alone and skips editable text fields. The reset dialog preserves layout settings and visit stamps while clearing progress. Controller interlock simulation passed: after a joined pad disconnects, a held input on reconnect keeps the lock; neutralizing it clears the lock and allows explicit Resume.

## Fixtures and limits

The fixture set has 7 green and 12 red cases. It covers mapped key plus seat results, the Windowball right gamepad, Perspective Break seat-1 keyboard/controller controls, Zoo’s explicit seat-tagged buttons, and the attribution gaps above. Red fixtures show key changes or missing metadata; they do not mutate product sources.

The immediate accessible fixes are small: add `data-seat` to each seat-specific touch control, classify Camera Tag F as Seat 1 in duo mode, and make remapping context-aware for G02/G04/G06. Director’s Cut needs an explicit decision about turn attribution. Settings currently tell players to keep the original layout for two-player games, but mode-aware remapping would make the alternate layout safer without relying on that instruction alone.
