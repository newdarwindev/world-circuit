# Twilight cast authoring

Three original seated cast actors were modeled from the local Wolf, Fox and Bat JPG/PNG guidance. The source image SHA-256 values, exported GLB hashes, mesh counts, node counts and clip metadata are recorded in `report.json`.

## Rebuild

From the workspace root, the offline authoring and CPU proof command is:

```sh
umask 077 && python3 -B native/tools/blender_job.py native/art/twilight/build.py
```

For a quick source/export refresh that keeps the existing `.blend` masters and renderer proofs:

```sh
umask 077 && python3 -B native/tools/blender_job.py native/art/twilight/build.py --exports-only
```

The bounded helper runs the local Blender 4.5.8 binary offline with three CPU threads. It writes `native/project/cast/{wolf,fox,bat}.glb` and the compact evidence report here. Full runs also write authoring masters and 1440×1080 Cycles CPU frame-72 proofs under `private/dec31/atelier/twilight/`.

## Delivered clip

Each GLB contains a single named `Take` animation at 24 fps, with a sampled time range of 0–8 seconds (frames 1–193). The first beat is idle through frame 48, the attentive species gesture occupies frames 49–120, and frames 121–192 settle. Frame 193 repeats the frame-1 pose. The clips include breathing, attention movement, blinks, hand/wing articulation and tail or ear follow-through where applicable.

Actor roots are identity transforms, facing -Y in Blender Z-up coordinates. After joining the detail meshes, the builder bakes the active primitive's object transform into the combined vertex data before resetting its origin; this preserves authored floor and eye coordinates in the GLB. Each export has its rig and one skinned cast mesh only. Proof furniture, camera and lights are excluded. The observed meshes remain comfortably below the 125k triangle and 8 MB limits.

The private `pose_check.gd` harness loads each GLB through the same Godot `GLTFDocument` path as `production.gd`, seeks 0, 48, 81, 146 and 191, and evaluates the imported JOINTS/WEIGHTS against the live skeleton and bind poses. `godot-poses.txt` records the resulting skinned vertex bounds. Pupils land around Y=1.45 at rest, all actor geometry reaches the floor at Y=0, and the measured head bounds remain stable through frame 81.

## Scope

This is stylized, original game art built from modeled forms, layered fur tufts, clothing panels and stitched accents, facial details, whiskers, strung beads, costume trim and articulated species features. The bat has a darker plum palette, a compact muzzle, tall ears, wing membranes and mint trim to distinguish it from the wolf. The report validates file structure, one clip, its duration, mesh budget, source hashes and root transform. The Cycles images are local authoring proofs, not engine screenshots. Godot import, draw-call behavior, runtime deformation and in-game framing require the lead's integration checks.

## Degenerate-face correction

The two front pocket flaps use an 18 mm cloth panel depth. Their original 12 mm bevel generated 46 collapsed corner triangles in each glTF. The bevel is now 4 mm, preserving the rounded flap silhouette while keeping the bevel smaller than the panel depth. `report.json` scans exported glTF triangle positions using the same squared-cross-product check as `native/tools/lod/build.py` (`<= 1e-20`); all three exported actors must report zero degenerate triangles for the authoring build to pass. The LOD metric and threshold are unchanged.

## RC7 release geometry

Values below come directly from the delivered GLBs. Authoring proofs describe the iteration when they were made. Runtime groom, eyelid shells and wardrobe meshes are separate.

| Cast | Triangles | Skin joints | Materials | Take channels | Bytes |
|---|---:|---:|---:|---:|---:|
| Bat | 90520 | 33 | 29 | 99 | 4742284 |
| Wolf | 83676 | 29 | 30 | 87 | 4700368 |
| Fox | 100188 | 32 | 34 | 96 | 5520944 |
