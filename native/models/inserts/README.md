# The tablet relay

The eight-second insert uses the same two skinned rigs, inverse kinematics and
prop transforms as the playable set. Lion and Eagle pass a working tablet
between them. Its face shows the original silent Camera Tag reel. Select
**Sources → Lion and Eagle** in the projection room to play the packaged version.
The film is a presentation source. Switch back to the live desk for interaction.

## Reproduce a take

The packaged `native/project/cinema/relay.ogv` is ready to use offline. To
make a new one, run from the repository root with Godot 4.5.1, Blender 4.5.8
and Python 3.9 or later. The encoding step needs FFmpeg, ffprobe, a C compiler,
pkg-config, libtheora and libogg. Use an empty output directory.

```sh
work=$(mktemp -d)
godot --headless --audio-driver Dummy --path native/project \
  -s res://qa/bake_relay.gd -- --out "$work/take.json"
python3 -B native/models/inserts/render_intercut.py --check
blender --background --factory-startup --threads 2 --python-exit-code 4 \
  --python "$PWD/native/models/inserts/render_intercut.py" -- \
  --root "$PWD" --outdir "$work/render" --take "$work/take.json" --cuda --samples 72
python3 -B native/models/inserts/encode.py "$work/render" --target "$work/verified"
python3 -B -m unittest discover -s native/models/inserts
```

Add `--still 75` to the Blender command for a single proof. This cannot be
encoded as a master. CUDA mode requires a visible Cycles CUDA device. Omitting
`--cuda` selects EEVEE and may require an offscreen graphics context. It does
not reproduce the lighting of the Cycles master.

The binder aligns rest bones in metres and checks evaluated joint positions
at ten samples. The source capture requires contact in all 192 frames and
rejects any grip discrepancy above 45 mm. The encoder requires at most 1 mm
of joint deviation, both matching cast hashes and the expected screen
recording. It decodes 192 distinct PNGs and checks for one silent Theora
stream at 1280 × 720, 24 fps and eight seconds. The sidecar retains source,
pose, frame and clip hashes. GPU renders can vary slightly between runs.
Re-encoding the same 192 PNGs twice on the test machine produced identical
bytes. Inspect the resulting movie before copying the pair into the game.
