# Panorama room shells

`build.py` makes static, closed 360-degree room shells for all 15 World Circuit
characters. It imports the existing interior authoring module and calls its
palette, wall, landscape, framing, sconce, and geometry routines without editing
that module. It then completes the side, reverse, floor, and ceiling surfaces
and adds fixed built-in panelwork and lighting housings.

The capture origin is `(0, -2.716, 1.39)` in Blender Z-up coordinates, facing
`+Y`. The room spans `x = ±5.12`, `y = -6.90..1.58`, with floor top at `z=0`
and ceiling underside at `z=3.38`. The delivered GLBs contain only joined
architectural meshes and embedded materials; they do not contain characters,
devices, furniture, movable props, screens, or floor openings.

Run the full deterministic build from the repository root with the stock local
Blender wrapper:

```sh
umask 077
python3 -B native/tools/blender_job.py native/art/panorama/build.py
```

For a quick subset, append `--subset=owl,bear`. The builder checks GLB structure,
single-mesh export, external URI absence, triangle limits, and zero-area
triangles. It writes `report.json` beside the private shell outputs. Four CPU
proof views for Owl and Bear are generated when those proof images are absent.
