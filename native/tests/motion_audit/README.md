# Take motion audit

Run from the workspace root with the existing local Godot 4.5.1 build:

```sh
umask 077 && local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot --headless --path native/project -s res://qa/motion_audit.gd -- --qa --out "$PWD"/private/dec31/atelier/motion-audit
```

The harness loads all 15 production GLBs directly through Godot's GLTFDocument
and AnimationPlayer, then manually seeks each imported Take only. It
samples all 192 frames and the unwrapped source endpoint at frame 192 (8 seconds)
in three passes, records every local and global bone transform, checks 0/192 and
repeatability against Studio pose tolerances, and summarizes each bone's range.
It compares the 191→0 cyclic jump with ordinary adjacent steps at both clip ends.
It does not call the Studio cue/pose overlay. Blink, gaze and desk contact remain
`UNKNOWN` unless actual GLB tracks and joint data can support a stronger claim;
names alone are not treated as proof of closure, pupil direction or contact.

Machine-readable output is `motion-audit.json` in the chosen `--out` directory.
For release evidence, make a compact path-free summary with Python 3.9+:

```sh
umask 077 && python3 -B native/tests/motion_audit/summarize.py --report private/dec31/atelier/motion-final/full/motion-audit.json --glb-dir native/project/cast --out private/dec31/atelier/motion-final/motion-evidence.json
```

The compact output includes each source GLB SHA-256, measured closure/seam and
repeatability values with tolerances, blink/gaze/contact evidence states, and
the SHA-256 of the raw full report. It contains no local path fields. The
release run is stored in `private/dec31/atelier/motion-final/`.
