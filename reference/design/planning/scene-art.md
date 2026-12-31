# Scene and asset planning contract

**Status:** review proposal, version `v1`. This adds planning artifacts only. It creates no artwork, model, texture, animation, renderer, device claim, or work allocation.

## Contract boundary

`packages/contracts/protocol.d.ts` remains authoritative for game logic and the existing `View`:

```ts
type SceneItem = { id: Id, primitive: 'box'|'disc'|'line'|'glyph', p: XY, size: XY, paint: Id }
type View = { items: SceneItem[], prompts: Id[], scores: Int[] }
```

`assets/scene.schema.json` describes an optional sibling record, not a replacement or extension of `View`. The runner pairs it with the exact game, mode version, frame, local tick, observer and view index. The scene adapter may resolve asset references and draw 3D presentation. The base `View` remains complete and is always drawn when the extension is absent, incompatible, rejected or unsupported. `View.items`, prompt IDs, scores, accepted inputs, events, collisions, ownership and scoring stay authoritative. A scene extension cannot poll input or produce gameplay decisions.

Protocol `Data` permits integers but not floating point values. The extension therefore transports world positions as integer millimetres and yaw as integer milli-degrees; the renderer converts units at its boundary. This retains the 3D draft’s right-handed space, Y-up axis, +Z actor-forward direction, metre scale and half-metre placement grid without introducing non-integer wire values. It does not change protocol `XY`, whose signed integer coordinates remain 2D scene-item values.

`assets/manifest.json` pins all eight protocol game IDs to their lowercase mode IDs and `v1`. It lists only the four protocol primitives as fallback assets. The animal roster is an evidence ledger, not an asset release list: all 15 entries carry `HOLD_UNVERIFIED_S3` and no binary reference. The lightweight starter is the existing `View` rendered with those primitive shapes; no mesh or artwork is needed to exercise compatibility.

### Example pairing

The base value below is the complete protocol `View`. A renderer can use it even if the extension cannot load:

```json
{
  "items": [
    { "id": "ball-main", "primitive": "disc", "p": { "x": 0, "y": 0 }, "size": { "x": 12, "y": 12 }, "paint": "ball" }
  ],
  "prompts": ["throw"],
  "scores": [0, 0]
}
```

Its optional, synthetic sibling record follows the new schema and refers back to the base item by its stable ID. Millimetres are integers; asset IDs are catalog references, not files supplied here.

```json
{
  "schema": "ndwc.scene-view-extension",
  "version": "v1",
  "game": "G06",
  "modeVersion": "v1",
  "frameId": 1,
  "localTick": 119,
  "observer": 0,
  "viewIndex": 0,
  "viewport": { "canvasPx": [1280, 720], "rectMillionths": [0, 0, 1000000, 1000000] },
  "coordinateSpace": {
    "handedness": "right", "up": "+Y", "unit": "metre",
    "millimetresPerUnit": 1000, "actorForward": "+Z"
  },
  "camera": {
    "id": "cam-safe", "targetId": "ball-main", "rangeMm": 4000,
    "fovDeg": 50, "pitchDeg": 0, "safeAnchor": "cam-safe"
  },
  "entities": [
    { "id": "ball-main", "asset": { "id": "core-disc", "revision": 1 }, "positionMm": [0, 1000, 0], "yawMilliDeg": 0 }
  ],
  "itemBindings": [
    { "itemId": "ball-main", "asset": { "id": "core-disc", "revision": 1 }, "fallback": "base-view-item" }
  ],
  "cueIds": ["throw"]
}
```

This sample is hand-authored synthetic data, not a runtime capture or 3D approval. Without it, the base disc and prompt still appear. For bad or unknown asset references, use the declared fallback and retain the original base view. Never defer the simulation tick while resolving artwork.

## Original, low-cost asset path

[Eight original door marks](../assets/door-marks.json) give each venue its own 24-unit outline, a verb, a paint label and a primitive fallback. These are unapproved path records for review. Their hashes cover the point arrays. They introduce no character art, mesh or runtime dependency.

The initial design has no animal artwork. Use protocol `box`, `disc`, `line` and `glyph` items for stage blocking and the 2D fallback. Keep scene shells, props, gates and characters as data-only catalog placeholders until the source and evidence gates below pass. If an original animal pilot is later requested, use artist-authored simple primitives and joint pivots first; the supplied 3D draft estimates 8–16 human hours and 10–20k assumed tokens for a two-room/one-throw primitive exercise. That estimate is not the 15-pair scope, an approval, or a device result.

For any later export, use the supplied class ceilings (near/middle/far triangles): room shell 20,000/10,000/4,000; animal 8,000/4,500/1,800; monster module 2,000/900/300; prop and ball 800/400/96; gate 1,600/1,000/240. The animal rig ceiling is 24 joints and the texture edge ceiling is 1,024 px. These are proposed asset limits, not measured throughput.

## Animal and source status

The AniAgents R1 brief describes 15 concept frames. Its source ledger records R1 concept frames and R3 scene parodies; the R3 manifest’s 15 matching hashes establish file continuity only. The brief explicitly says no current authorized copy or version of the canonical S3 set was examined and requests an identity decision before final meshes. The editable source README independently says canonical character and room verification is pending. Therefore every roster entry, including Leopard, Beetle and Otter, is held. R1 appearance notes can identify review questions; they cannot authorize a final identity, inferred back surface, material, room geometry or production export.

Before removing a hold, record an authorized canonical S3 revision and digest, owner acceptance of front/side/back and hidden room surfaces, rights/provenance, an immutable asset revision, and a tested 2D fallback. A changed canonical source resets the affected review. No R1/R3 image is copied into a production asset by this proposal.

## Budget reconciliation

The local XLSX workbook and the editable `budget.csv` agree on the supplied base estimates:

| Scope | Base hours | Base tokens (thousands) | Boundary |
| --- | ---: | ---: | --- |
| Full 15 character + 15 room asset package | 848 | 1,510 | Asset work and shared setup |
| Owl + Cat + Beetle + shared setup pilot | 238 | 420 | Pilot estimate, all three identities remain held |
| Creative MCP + director UI | 232 | 420 | Separate engineering/review package |
| Approved-media composition | 60 | 110 | Separate package; no media approved here |
| Full offline scope | 1,140 | 2,040 | Includes the three rows above |

The pilot components reconcile as Owl 66 h/120k, Cat 34 h/60k, Beetle 66 h/120k and shared setup 72 h/120k. The smaller 8–16 h / 10–20k estimate is only the separate primitive-parts exercise described above. Tokens are planning assumptions; they are not a metered allocation, quota, reservation or spend authorization. The workbook is a capacity calculator, not evidence of renderer performance. Current measured allocation in this plan is zero.

The scene draft’s compact and standard profiles are ceilings for a complete frame, including both views and the shared overlay. The synthetic two-view example totals 76,000 triangles and 62 draw calls (37,000/29 per view plus 2,000/4 shared overlay), against compact ceilings of 90,000 triangles and 80 calls. It also proposes 32 MiB sampled textures, 12 materials and 1,024 px maximum texture edge. This arithmetic is a planning check only. No phone, workstation, frame-time percentile or thermal result has been measured. Standard ceilings are 240,000 triangles, 150 calls, 80 MiB, 20 materials and 2,048 px.

## Evidence gates and acceptance

1. **Contract:** validate schema examples and reject unknown major versions, invalid IDs, out-of-range values and excess views/items. Rejection leaves the base `View` and scene revision unchanged.
2. **Fallback and parity:** for every mode/version, run the same pinned replay with the extension absent, present, invalid and unavailable. Compare complete simulation state/events, scores, prompts and accepted inputs. Only pixels may change. Verify all four primitive fallbacks and the two-player view limit.
3. **Asset provenance:** require an approved immutable catalog revision, rights record, source digest and fallback for every non-primitive asset. No animal or room leaves hold until canonical review is recorded.
4. **Render budgets:** use the same fixed worst-case two-view fixture and capture device/runtime/build, scene and asset revisions, viewport, triangle and draw counts, sampled texture bytes, material count and p50/p95/p99 frame times. Pass only when each measured value is within the selected profile, including p95/p99; otherwise reduce optional detail or mark that tier unsupported.
5. **Product integration:** capture normal launch, guest route where applicable, return, restart, resize, two-seat view and a rollback to the unchanged 2D path. Preserve the current offline reference artifact. A successful synthetic check is not a device qualification.

Keep an acceptance record with fixture/replay digest, protocol and mode pins, catalog digest, device/runtime, OS/browser or engine version, viewport, capture method, raw metrics, result, reviewer and date. Do not claim scale, canonical approval, 3D readiness or physical-device support until those records exist.

## Local evidence references

- `packages/contracts/protocol.d.ts` — `G01`–`G08`, `Id`, integer `Data`, `SceneItem`, `View`, frame and plugin version shapes.
- `reference/portfolio/12-astra-max-architecture/NDWC-Architecture-Review.md` — mode-to-module mapping, scene boundary, preservation and evidence stages.
- `reference/portfolio/11-general-notice/ND-WC01-General-Work-Notice-R1.pdf` — owner-review proposal, eight product modes, source-first contract and no infrastructure dispatch.
- `New-Darwin-World-Circuit-3D-Design.pdf` and `reference/portfolio/14-astra-max-3d/NDWC-3D-Examples.json` — coordinates, primitive fallback, class caps, synthetic frame arithmetic and explicit `HOLD_UNAPPROVED` example.
- `Etc-Proposals-AniAgents-3D-Studio-R1.pdf` — R1 design proposal and explicit canonical S3 review gap.
- `reference/portfolio/10-studio/Etc-Proposals-AniAgents-3D-Studio-R1-Sources.csv` — R1/R3 source manifest and per-image hashes; continuity evidence only.
- `reference/portfolio/10-studio/Etc-Proposals-AniAgents-3D-Budget-R1.xlsx` and `reference/portfolio/10-studio/Etc-Proposals-AniAgents-3D-Studio-R1-Editable.zip` (`budget.csv`, `README.md`) — checked base estimates and their planning-only boundary.
