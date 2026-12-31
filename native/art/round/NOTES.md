# Round cast authoring

`build.py` deterministically authors Bear, Otter and Panda with Blender 4.5.8. From the workspace root:

```sh
umask 077
python3 -B native/tools/blender_job.py native/art/round/build.py
```

The source creates packed procedural fur and cloth textures, articulated meshes and one `Take` clip per actor. The released Bear, Otter and Panda each have 23 skin joints after facial articulation. They contain 81,100, 66,858 and 63,150 source triangles respectively, excluding the runtime groom. The images are embedded. Sampling frames 0–192 at 24 fps produces an exact 8-second clip in Godot while retaining a matching wrap key at frame 193.

## RC7 release geometry

Values below come directly from the delivered GLBs. Authoring proofs describe the iteration when they were made. Runtime groom, eyelid shells and wardrobe meshes are separate.

| Cast | Triangles | Skin joints | Materials | Take channels | Bytes |
|---|---:|---:|---:|---:|---:|
| Bear | 81100 | 23 | 18 | 69 | 4741220 |
| Otter | 66858 | 23 | 18 | 69 | 4237524 |
| Panda | 63150 | 23 | 17 | 69 | 4292936 |
