# Garden actor rebuild

## Scope and rebuild

Beetle and Frog were rebuilt from the local Studio R1 portraits at
`local-inputs/art/{Beetle,Frog}.jpg`. Their authored geometry includes
articulated hands, layered eyes, fitted jacket pieces, and Beetle's overlapping
elytra. Named PBR materials and deterministic UV coordinates are exported for
the shared shader. No external assets are used.

From the workspace root, regenerate both GLBs and local Blender previews with:

```sh
umask 077 && python3 -B native/tools/blender_job.py native/art/garden/build.py
```

The script writes the two cast GLBs, editable masters and 1920×1080 re-imported
frame-72 previews under `private/dec31/atelier/garden/`, and current metadata in
`evidence.json`. The evidence records source and product SHA-256, sizes,
materials, UV primitive count, mesh/triangle totals, skin and animation data.
Both GLBs contain one 8-second `Take` animation and remain under 60 primitives,
140,000 triangles and 8 MB.

The exporter also checks every triangulated GLB primitive using the exact
cross-product-squared `<= 1e-20` criterion used by the LOD report. Tailored
fabric panels keep solid geometry without a bevel pass that had emitted
near-coincident corner vertices.

## Review

Godot's read-only survey ran against a scratch copy of the project. Current
survey output is in `private/dec31/atelier/garden/godot-proof-current/` with
room and face screenshots and `survey.json`. Earlier survey images are retained in `godot-proof/` and `godot-proof-current/` for comparison. The new renders were visually inspected after
reference comparison and a second face pass.

## Limits

These are polished, stylized actors; they do not reach photorealism. The hands,
face details and suit construction are modeled from reference cues but remain
simplified. The Godot survey checked the isolated cast assets and sampled
animation, not final stage composition or owner approval. Preview floor, camera
and lights are confined to editable Blender masters and do not appear in the
GLBs.
