# S3 Owl portrait variant

`build.py` imports the raptor factory's `Silversmith`, stock geometry sections, skeleton and animation functions, then authors a softer eye/brow and golden beak. The material palette uses teal, ivory, warm wheat and restrained dark accents. The exported GLB stays under `private/dec31/atelier/nocturne/`.

Blender 4.5.8 export: 79,732 triangles, 21 joints, `Take` at 8 seconds. The ordered joint-name array matches `native/project/cast/owl.glb`. Output digest and counts are in `private/dec31/atelier/nocturne/build-report.json`.

The real portrait QA was run twice with Godot 4.5.1 Metal, 960×600, first against the existing cast and then with only the private copy's `cast/owl.glb` replaced by this variant. The existing `Head.isolate` retained 42,794 variant triangles. Both runs completed `PORTRAIT_TEST 1 []`; both have `seek_mismatch=0`, `blink_envelope=1.0`, and zero bead grip error. The output screenshots and reports are under `private/dec31/atelier/nocturne/{before,after}/`.

The integrated release now selects this variant for portraits and retains the dark Owl for the room. To repeat the portrait test on the integrated source, set the engine path as explained in the native README. Use a new output directory.

```sh
umask 077
python3 -B native/tools/blender_job.py native/art/nocturne/build.py
"$GODOT_BIN" --path native/project --resolution 960x600 -s res://qa/portrait.gd -- --qa --subset owl --shots 42,81,96,140 --out "$PWD/../owl-check"
```
