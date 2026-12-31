# Director MCP adapter

The project root is the checkout root containing `native/`. From that root,
run the stdio server with the locked official MCP SDK:

```sh
umask 077
mkdir -p private/dec31/atelier/director/studio-exchange
uv run --locked --project native/director python -B native/director/server.py \
  --output-dir private/dec31/atelier/director/studio-exchange
```

`--output-dir` (or `DIRECTOR_OUTPUT_DIR`) is an explicit, existing directory.
The server resolves it at launch and confines take writes and Godot exports to
that directory. Without it, draft operations and preview work remain available,
while `take_save` and `take_export_godot` return `output_dir_required`. The
server never writes either source fixture. It loads saved takes only from the
configured directory at startup. Saved names are `<take-id>.take.json`; exports
are `<take-id>.godot-cues.json`.

The `blender_inspect_actor` tool accepts only the 15 catalog animal IDs. The
server supplies its own fixed `native/tools/blender_job.py` wrapper and
`native/director/blender_inspect.py` script, resolves the ID under
`native/project/cast/<id>.glb`, captures Blender output, and returns one
structured JSON report. It accepts a timeout from 1 to 120 seconds; on expiry
it terminates the complete local process group. It does not accept paths,
scripts, Blender expressions, or shell fragments from MCP callers.

To point the fixed wrapper at another installed Blender executable, set its
documented environment override from the project root:

```sh
BLENDER=/path/to/Blender.app/Contents/MacOS/Blender uv run --locked --project native/director python -B native/director/server.py
```

Use `python -B native/director/tests/verify_blender_mcp.py` through the same
`uv run --locked --project native/director` environment to exercise separate
live stdio sessions for Owl and Cat:

```sh
uv run --locked --project native/director python -B native/director/tests/verify_blender_mcp.py
```

## Save and Godot exchange

`take_save(take_id)` stores an immutable snapshot in the configured directory.
`take_export_godot(take_id)` accepts only a save loaded from or created in that
directory; it never exports the active draft or overwrites the source fixture.
The saved revision includes explicit media grants. `mock-card` begins with
preview and output both denied. A later grant does not retroactively change an
earlier save, and a current revocation gates replay or export immediately.
Preview and output are separate scopes.

Godot export JSON follows `godot-cues/1`:

```json
{
  "schema": "godot-cues/1",
  "take_id": "approved-save-id",
  "source_take_id": "owl-review-r01",
  "fps": [24, 1],
  "frame_range": [0, 192],
  "end_exclusive": true,
  "cuts": [[0, "A"], [72, "B"], [120, "A"]],
  "cues": [{
    "frame": 88, "camera": "B", "pose": "point",
    "emotion": "focus", "intensity": 0.75, "inset": false,
    "actor": "owl", "clip_time": 3.666667,
    "media": "mock-card", "permission_scope": "output",
    "preview_granted": false, "output_granted": false
  }]
}
```

The delivered file has 192 cue objects, one for each frame 0–191. Godot can
index `cues[frame]` directly, select the camera name at each frame, and map the
pose/emotion to actor controls. `inset` is the output permission gate. The
normalized view rectangle, opacity, layer and fit remain in the saved take's
`views` field. No interpolation or model inference is part of replay.

## Offline protocol checks

Two independent local stdio clients compare tool names, schemas and every
valid/invalid result. The suite exercises all scene operation families, stale
revision and atomic rollback, preview cancellation while queued, in progress
and one frame from completion, plus grant/revoke and save/export exchange:

```sh
umask 077
DIRECTOR_TEST_REPORT=private/dec31/atelier/director/exchange-verification.json \
  UV_OFFLINE=1 uv run --locked --project native/director python -B \
  native/director/tests/test_exchange_protocol.py
```

The test creates two temporary output roots under the private atelier directory
and removes them after comparison. Its optional report path is supplied by the
launcher environment. The lock contains public PyPI package records and no
workstation paths or private indexes.

## Blender proof stills

`blender_render_proof(actor_id, frame, azimuth_deg, proof_id,
timeout_seconds=120)` accepts the same 15 actor IDs as inspection, Take frames
0–191, azimuths from −180° through 180°, and a lowercase proof ID. It uses the
fixed `native/tools/blender_job.py` wrapper and a fixed Blender script. Output
is a 512×512 RGBA PNG with a transparent background and fixed three-light
studio setup. No render settings, paths, scripts or shell text are accepted
from the MCP caller. Both inspection and rendering clear factory-startup scene
objects and orphan data before importing the GLB, so Blender's default cube
cannot affect geometry counts or appear in the proof.

The already configured output directory must exist and be outside the
`native/director/` source tree. The still and JSON provenance sidecar go under
its `proofs/` child. A proof ID is immutable; an
existing PNG or sidecar makes the call fail rather than replace either file.
MCP replies contain only relative filenames, frame, azimuth, output size,
renderer and byte count. The sidecar records the cast GLB SHA-256, Take clip,
sample frame/time, camera azimuth, evaluated bounds and renderer version. It
does not contain the configured directory path.

Run the real render test by selecting an existing explicit output directory:

```sh
mkdir -p private/dec31/atelier/director/proof-owl-clean-run
DIRECTOR_PROOF_TEST_OUTPUT_DIR=private/dec31/atelier/director/proof-owl-clean-run \
DIRECTOR_PROOF_TEST_REPORT=private/dec31/atelier/director/blender-proof-clean-verification.json \
DIRECTOR_PROOF_ID=proof-owl-frame-048-clean-run \
DIRECTOR_PROOF_EXPECT_OWL_TRIANGLES=80052 \
DIRECTOR_PROOF_FRAME=48 DIRECTOR_PROOF_AZIMUTH=0 \
UV_OFFLINE=1 uv run --locked --project native/director python -B \
native/director/tests/test_blender_proof_mcp.py
```

The defaults render Owl at frame 48 and azimuth 0°. The test checks the PNG
signature and RGBA alpha channel, requires source and evaluated totals to both
equal 80,052 triangles, inspects the same GLB through the read-only tool, and
confirms that a duplicate proof ID is rejected. Use a new output directory and
`DIRECTOR_PROOF_ID` for each later render because proofs cannot be replaced.
