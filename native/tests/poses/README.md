# Pose and playback qualification

Run from the workspace root with the local Godot 4.5.1 binary:

```sh
umask 077 && local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot --headless --path native/project -s res://qa/poses.gd -- --qa --out "$PWD/private/dec31/atelier/poses"
```

The harness loads the actual `stage.gd`, `production.gd`, cue sheet, and GLB actors. It records all 180 actor/expression/pose combinations, checks repeated weights and neutral restoration, runs three full 192-frame Owl playback loops with non-linear seeks and actor reopen, and records cut/lens/focus values. `poses.json` is the machine-readable result. Blink status is explicitly `unknown` when the cue schema or rig does not expose enough evidence to prove eye closure.
