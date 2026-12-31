# Studio overlay and consent QA

`native/project/qa/overlays.gd` exercises `app/panel.gd` and `app/over.gdshader` with generated local textures. No stream, browser, bridge, camera, desktop or external system is started.

The layout matrix is exactly 4 synthetic source IDs × 3 source aspect ratios × 3 opacity levels × 4 states = 144 rows. States are `current`, `recorded`, `stale`, and `disconnected`. It checks visible/state/texture/alpha plus content and crop bounds. Preview and output grants are checked independently in separate consent cases. Four aspect/fit combinations per ratio (24 edge samples total) verify crop coordinate error no greater than one source pixel.

The live viewport readback uses six linear-light patches, including opacity 0%, 50%, 75%, and 100%, premultiplied half-alpha, and transparent source. Expected display-sRGB channels are compared to actual viewport pixels with an absolute tolerance of `1/255`. Revocation is read back for both preview and output: each scope renders an opaque synthetic pixel, is revoked between source-frame and next-frame readbacks, then compares the full viewport with a pre-source background frame. Passing means zero changed pixels above `1/255`, plus hidden panel and null bound texture.

## Rerun

Use Godot 4.5.1 from this checkout and a fresh absolute output path:

```sh
umask 077
local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot \
  --path native/project -s res://qa/overlays.gd -- \
  --qa --out "$PWD/private/dec31/atelier/overlay-final/runNN"
```

A passing run exits 0 and writes `overlay-qa.json`, `gpu-patches.png`, and before/background/after readback PNGs for both revocation scopes. The QA window is 512×320 and does not capture the desktop.

## JSON contract for `check_outputs.py`

`report.schema.json` describes `wc-overlay-qa/2`. Require all top-level fields in that schema, `success=true`, and an empty `failures` array. Check the following semantic invariants in addition to schema validation:

- `matrix_rows` has 144 unique `(source_id, aspect, opacity, state)` tuples and every `pass` is true. Source IDs are `mock-card`, `studio-browser`, `camera-two`, `recorded-r1`; aspects are `landscape-16x9`, `landscape-4x3`, `portrait-9x16`; opacity is `0`, `0.5`, or `1`; states are current/recorded/stale/disconnected. `scope` is preview in this matrix. Current and recorded rows with opacity above zero must be visible with a bound texture and matching alpha. Stale/disconnected and zero-opacity rows must be hidden with no texture.
- `crop_samples` has 24 passing rows; each `error_source_pixels` component is in `[0,1]` and `tolerance_px` is `1`.
- `gpu_patches` has six passing rows; every `absolute_error` component is no greater than `tolerance` (`1/255`).
- `revocation.checks` has exactly one preview and one output row. Both have `changed_pixels_after_revoke=0`, `texture_detached=true`, `hidden_after_revoke=true`, and `pass=true`; `revocation.pass=true`.
- The four `cases` summaries are all `pass`. The matrix summary has 144 checks; crop summary has 24 checks.

The exact observed schema, row details, readback values and device metadata are retained in `private/dec31/atelier/overlay-final/run04/overlay-qa.json`.

## Evidence and limitations

Run `run05` passed on Godot `4.5.1.stable.official.f62fdbde1`, `forward_plus`, Apple M1 Pro (`Apple7`). JSON Schema validation passed. It reported 144 matrix rows, 24 crop samples, six GPU patches and zero changed pixels in each of 163,840-pixel revocation readbacks. Maximum compositing channel error was `0.00254903`, below `0.00392157` (`1/255`).

This is isolated panel/shader QA with synthetic inputs. It does not validate host signal routing, live expiry scheduling, capture adapters, replay or thumbnail paths, scene depth occlusion, nor other GPUs/drivers. Recorded state is simulated by the panel's frozen flag.
