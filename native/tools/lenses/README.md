# Registration of the fifteen filmed displays

The R1 reference camera is a recording. Godot draws a separate texture on the display in that recording. No character or room pixels are moved. Angled displays use a projective transformation. A point outside the screen, inside a foreground occluder or in a letterbox must not send input to the projected content.

## Anchors and measurement

`anchors.json` records a hand-reviewed clockwise quad in 1280 × 720 pixels and up to two silhouettes per actor. The review used frames 0, 72, 120 and 191. The runtime uses `project/takes/lenses.json`. The starting anchors are followed by 48 measured positions per actor, every fourth frame with frame 191 included. Corners and occlusion vertices are interpolated between those measurements. The tracked silhouettes share the display transform. Deformation of a paw relative to the panel needs a separate visual check.

`measure.py` decodes the local silent Theora recordings in memory with FFmpeg. It uses forward and backward Lucas–Kanade tracking on the display region, rejects unreliable matches and fits a robust transformation for each sample. Ganesha uses the surrounding bezel because the desk has few stable markings. `registration.json` records the reel hash, inliers, landmark residuals and corner movement relative to the anchor. Minimum support was 13 inliers. Maximum observed displacement was 16.174 px. The largest 95th percentile inlier residual was 1.4296 px. These relative measurements do not establish an absolute one-pixel match or a 4K sky seam pass.

## Local verification

From the source root run `python3 -B native/tools/lenses/check.py` for schema, bounds and polygon checks. To reproduce tracking with the approved local FFmpeg and OpenCV analysis environment, run the following in a fresh output directory.

```sh
python3 -B native/tools/lenses/measure.py --out /absolute/path/to/new-registration
```

The recorded measurement environment used NumPy 2.0.2 and opencv-python-headless 4.11.0.86. Compare the new registration metrics and lens map before replacing any review inputs. The game needs neither package to play.
