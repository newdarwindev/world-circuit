# Ganesha scribe asset

The procedural actor follows the supplied R1 portrait: warm peach rose elephant hide, broad flared ears, paired ivory tusks, soft amber eyes, fine warm bronze spectacles, swept espresso hair, burgundy tailoring, and an embroidered ivory shirt. A small modeled saffron and vermilion tilak is present as requested. Crown and additional sacred adornments from the alternate image are omitted. No images or external assets are embedded.

The writing point is actor-local Blender `(-0.10, -0.82, 0.83)`. The paper plane is horizontal XY with normal `(0, 0, +1)` at `z=0.83`. That matches the flattened tablet transform confirmed by the room owner. The stylus runs up and back toward the curled trunk. The root-relative `WritingGrip` traces a short 18 mm lateral, 6 mm fore/aft finishing stroke. Blender sampled the evaluated graphite tip over 17 points from rest, stroke, settle, and loop endpoints: maximum page-normal error was 0 m in the sampled result.

## Build and evidence

From the repository root:

```sh
umask 077 && caffeinate -i python3 -B native/tools/blender_job.py native/art/scribe/build.py
```

The initial Blender 4.5.8 pass generated an editable master and studio renders under the private atelier. The GLB is 2,046,056 bytes, has 132,112 estimated triangles with modifiers, 46 draw units, 72 nodes, 46 meshes and one skin. Its sole clip is `Take`, with an exact 0–8 second accessor range at 24 fps and matching loop endpoints. The export contains no camera, light or studio objects, and keeps an identity root. Meshes carry UV maps and materials have descriptive names. `evidence.json` records the content hash and sampled contacts.

## Initial Godot survey

The source project was copied to the private atelier, the generated GLB was placed in that copy, and the requested Godot 4.5.1 survey ran at 1250×824, sample 80, views `room,face`, subset `ganesha`. It completed with `SURVEY_DONE 1 []`. Outputs are `private/dec31/atelier/scribe/godot-proof/ganesha-room.png`, `ganesha-face.png`, and `survey.json`. The integrated screenshots show the repaired attached ears and the pencil reaching the flattened tablet. At these fixed cameras the lower trunk partly occludes the pencil grip, though the graphite tip is visible near the page; the numeric tip-plane sampling is the more precise contact check.


## Fit correction candidate

The original production GLB and project remain untouched. `build.py` now writes a candidate to `private/dec31/atelier/scribe-final/ganesha-candidate.glb`. The fit pass adds a tapered skin neck under the cranium, a closed fitted standing collar, and a shirt panel/lapels sampled onto the jacket profile. Shoulder caps overlap the torso and the cuffs are continuous wrist rings. Hands, rig bones and the eight-second `Take` remain unchanged.

The candidate was tested in an isolated copy at `private/dec31/atelier/scribe-final/project`; the real Godot Metal renderer completed `res://qa/gallery.gd -- --qa --out <absolute> --subset ganesha --inspect` with 12 checks passed and none failed. Screenshots (`ganesha-body.png`, `ganesha-side.png`, `ganesha-face.png`) and `gallery.json` are in `private/dec31/atelier/scribe-final/godot-proof/`. The export is 137,976 Blender triangle estimate, one skin, 47 meshes and a single 0–8 s `Take`; Godot imported 25 joints and 72 tracks.

## Integrated asset

The approved source lineage and production path stay the same. The revised jacket, shoulder caps, collar and neck are in the RC7 room model. The exported GLB contains 84,056 indexed triangles across the live meshes. The earlier 137,976 figure is the pre-export Blender estimate. Use `evidence.json` for this revision. The separate crowned portrait keeps its independent head.
