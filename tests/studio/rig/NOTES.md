# Procedural character rigs

`src/studio/rig.js` exposes `globalThis.WCRig` with a deterministic `sample()` pose evaluator and a `draw()` adapter for the existing sphere/box renderer. It covers all 15 studio roster types and composes a shared planted-leg, torso, head, eye and arm rig with species-specific ear, wing, shell, muzzle, tail, foot and wardrobe details. `state.motion` blends from the provided prior pose/emotion/direction into the current state. Movement and blink phases use only caller-supplied `now` and `phase`; reduced-motion freezes cyclical movement.

The browser qualification patches the old studio's `animal()` adapter in memory, then renders through the original WebGL room and compositor. The baseline call passes `active` in the `now` parameter slot and leaves `active` undefined; the scratch adapter corrects that call signature in memory to test the new contract. It does not edit `studio.js`. The deterministic mock-callback checks cover transition endpoints, eye tracking, facial state, hand-attached prop calls and LOD budgets. Mid detail stays at or below 42 primitive calls per character; far uses fewer than near for every type.

Run through the serialized offline browser slot:

```sh
umask 077
python3 -B tools/browser_slot.py python3 -B tests/studio/rig/driver.py \
  --out tests/studio/rig/results/runN
```

Gallery captures cover the whole roster in five groups of three; `gesture-near.png` shows the hand/wing gesture setup. `report.json` records source hashes, browser version, call counts and deterministic checks.

## Current evidence

- `results/run2/report.json`: initial successful renderer integration and deterministic/LOD checks.
- `results/run3/report.json`: roster contour pass and 15-type call counts.
- `results/run4/report.json`: in-front arm/wing pivot pass; mid counts range from 26 to 39, far counts from 24 to 31.
- `results/run8/report.json`: final pass with linear motion-blend weight, active-actor call validation, and visible near-detail slate gesture. Mid counts range from 27 to 40, far counts from 25 to 32. Rig SHA-256: `0b5ea898b7761e9a2208e822ba6af6bc6536d23b71611955ba60a83ea450f962`.
- The first run caught and fixed a palette binding error; it is retained in `results/run1/`.
- Browser qualification ran offline in Chrome `159.0.8154.113` at 1366×900 with no network requests or page errors.

This is a procedural first-pass rig, not the proposal's final authored turnaround, mesh skinning, UV/material set, or owner-approved character likeness. Review silhouettes, especially the provisional `climber`, `striker`, `striker2`, `director` and `ollo` mappings, before asset sign-off.
