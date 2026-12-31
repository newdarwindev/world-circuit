# Playback QA

Run after the local Godot app and bridge are available:

```sh
umask 077 && python3 tools/browser_slot.py env WC_NODE="$(command -v node)" local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot --resolution 1272x832 --quit-after 7200 --path native/project -s res://qa/playback.gd -- --qa --out "$PWD/private/dec31/atelier/playback"
```

The harness injects Godot `InputEventMouseButton` and `InputEventKey` only through the Studio stage. It does not inject into the OS or a desktop. It checks each mode's local bridge status and decoded image, the recorded Camera Tag preview path, pause/resume, F8 view mapping, focus release, hub and leave. Output and captured game textures are written to the requested private directory.
