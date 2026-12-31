# Room panorama calibration QA

`grid.gd` is a deterministic, shader-free Node3D fixture for the fixed room capture eye. Load it, add it to the render root, set `position` to the requested eye, and call `build()`. It places 15 saturated, unshaded sphere fiducials on a 2.4 m radius around a black interior shell. Marker RGB levels remain within 0–255; there is no HDR overflow. The axis markers encode `+X east = u .75`, `-X west = u .25`, `-Z center = u .5`, and `+Z seam = u 0/1`. Additional markers sample both seam edges, four intermediate horizon longitudes, upper/lower directions, and within about 2.16° of each pole.

`verify.py` measures exact marker-color centroids in a 4096×2048 rendered PNG, checks every center within 1 pixel, and verifies horizontal and vertical handedness plus modular separation across the horizontal wrap. It also checks six 2048² face PNGs independently: the -Z/+X/+Z/-X/+Y/-Y axis fiducials must land on their expected cameras and match a separate perspective projection from the face FOV in `camera.json`. This verifies face order and the top/bottom orientations in addition to the stitched equirectangular map. It does not call Godot camera APIs or infer a camera transform. The expected map and color list are separately encoded in the verifier.

For the 15 room masters, the verifier checks exact 4096×2048 dimensions, transparent pixels, variation in the top and bottom 16-row pole bands, and full-width/full-height near-black gap rows or columns. It records longest exact-black runs and first/last column differences as diagnostics; short black runs are ambiguous with intentional dark scene content and are not treated as gaps. A pixel test cannot prove room geometry, exposure, lighting revision or depth correctness. A clean grid result establishes the mapping for that render path; it is not evidence of room likeness or six-camera geometric equivalence.

Set `ROOT` to this checkout and `GODOT_BIN` to a Godot 4.5.1 binary. These commands work from any current directory, including a temporary directory:

```sh
ROOT=/path/to/nd-wc01-continuous-20261230
GODOT_BIN=/path/to/Godot-4.5.1
"$GODOT_BIN" --headless --path "$ROOT/native/project" \
  --script "$ROOT/native/tests/panorama/smoke.gd" -- \
  "$ROOT/native/tests/panorama/grid.gd"
```

Run the pixel and room checks after rendering:

```sh
python3 "$ROOT/native/tests/panorama/verify.py" \
  --grid "$ROOT/private/dec31/atelier/panorama/qa/grid.png" \
  --faces "$ROOT/private/dec31/atelier/panorama/qa" \
  --rooms "$ROOT/private/dec31/atelier/panorama/qa/rooms" \
  --out "$ROOT/private/dec31/atelier/panorama/qa/report.json"
```

Room inputs are expected as `<animal>.png` for the 15 IDs in `app/catalog.gd`. The input files are read only.
