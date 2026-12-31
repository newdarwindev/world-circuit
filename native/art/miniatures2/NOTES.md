# World Circuit carousel miniatures

Build all four models and final Blender previews with the bounded local wrapper:

```sh
umask 077
python3 -B native/tools/blender_job.py native/art/miniatures2/build.py
```

Each GLB has a scenery mesh at an identity root plus the independent nodes below. Moving parts use Blender world-coordinate origins and axes; GLB export applies the standard Y-up axis conversion. Their rotations are baked into mesh data and all node scales are unit. Splitting preserves the assembled positions and the reviewed render.

| GLB | Moving nodes and Blender-space pivots | Triangles | Materials | Meshes |
| --- | --- | ---: | ---: | ---: |
| `world-anarchy` | `Flame` at (-0.30, 0.12, 1.06) | 43,956 | 9 | 2 |
| `windowball` | `Ball` at (0.06, -0.12, 0.70) | 44,248 | 8 | 2 |
| `perspective-break` | `Compass` at (-0.02, -0.05, 0.93) | 30,340 | 9 | 2 |
| `director-cut` | `Mimic` at (0.03, -0.12, 0.70); `Strings` at (0.03, -0.13, 1.31) | 38,856 | 10 | 3 |

`Mimic` contains the complete creature, jaw, eyes, horns and arms. `Strings` connects the static control crown to the creature. There are no animations in these GLBs; the lead can animate the named nodes in Godot. `audit.json` records the actual exported node names/transforms and geometry bounds. Each island stays within 1.001 m horizontal radius; the foundation skirt reaches Z=-0.15 m, and the top elevations are 1.246–1.440 m. All models are under 48k triangles and 26 materials, with no image or external URI dependencies.

The Blender Cycles previews in `private/dec31/atelier/miniatures2/` were rendered from the requested (0,-4,2.2) view and visually reviewed after the final node split. Godot carousel integration and runtime lighting have not been tested; those remain with the engine owner.
