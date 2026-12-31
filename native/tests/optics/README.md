# Optics QA

This headless harness measures the published 192-frame Owl director take and the real room cameras A/B for all catalog actors. It does not render or use a GPU.

The director expected path is calculated independently from the take's cut boundaries and documented smoothstep equation. For each frame it derives the panel target from the device holder's world transform, computes the expected camera position and camera-to-target distance, and checks distance against the take's 1.10 m to 0.85 m focus ramp within 1 cm. It also projects the target to verify the composition center, checks focal length from the camera vertical field-of-view equation, and tests near clipping against all four active display-plane corners. At frames 0, 71, 72, 119, 120 and 191 it emits endpoint/cut measurements. The locked A camera uses the independent authored target and position constants.

For room A/B, it checks camera position, effective focal length, distance from the near plane to the nearest panel corner, and all four projected panel margins. Each margin must be at least 5% of the viewport dimension. `device_margins` uses the active screen rectangle's four physical corners, not the bezel; source letterboxing/cropping is outside this camera-placement test. No insert crop is applied in the room-camera margin check.

Run with the pinned local Godot binary:

```sh
cd /path/to/source
local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot --headless --path native/project -s res://qa/optics.gd -- --qa --out "$PWD"/private/dec31/atelier/optics/run
```

The harness writes `optics.csv` and `optics.json` under the requested output directory and exits nonzero on a failed criterion. Measurements use Godot's headless transform and camera projection APIs; this verifies scene geometry and projection math, not visual focus blur, rendered pixels, or temporal animation between the sampled director frames.
