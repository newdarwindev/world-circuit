# Window Ball on the set

This offscreen check compares three 15-second windows at a fixed Meeting Studio camera. It starts with the room alone, projects the original game onto the handheld and wall, then projects the live 3D board onto the same surfaces. Each projection starts a fresh match with a lens click and Space so a natural finish cannot replace part of the second workload. Each sample checks both texture routes. The last check switches back to the original view.

From a prepared checkout with Godot 4.5.1, Chromium, Node and the local bridge dependencies, set `GODOT_BIN`, `WC_NODE` and `WC_CHROME`. Use a new output directory per run.

```sh
"$GODOT_BIN" --headless --audio-driver Dummy --path native/project --check-only \
  -s res://qa/arcade_cadence.gd
xvfb-run -a -s '-screen 0 1680x1050x24 -nolisten tcp' "$GODOT_BIN" \
  --path native/project --audio-driver Dummy --display-driver x11 \
  --rendering-driver vulkan --rendering-method mobile --resolution 1440x900 \
  --max-fps 60 -s res://qa/arcade_cadence.gd -- --qa --out "$PWD/out/cadence"
```

`arcade-cadence.csv` contains consecutive observations. `arcade-cadence.json` reports p50, p95, p99 and counts above 16.667 ms and 33.334 ms separately from routing assertions in `results.json`. No pictures are saved during the timed windows. The native view count measures updates requested by the game. Browser intervals measure newly received images. Neither is a measurement of screen refresh.

The three workloads are sequential. The control runs without Chromium. Post-draw timing ends at the Godot render callback. It cannot establish display scanout, RDP performance or physical input latency.
