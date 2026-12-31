# Action-only seated cast leg proposal

## Scope and sources

This review set is isolated from `beta/` and `native/`. The generator imports existing full-detail GLBs, preserves every original source bone, and appends `thigh.L/R`, `shin.L/R`, and `foot.L/R` bones. It targets Cat, Lion, Leopard, Tiger, Bear, and Panda. Other cast are out of scope for this pass.

Visual references actually reviewed:

- `local-inputs/library/cat.win-portrait.png` and `cat.win-work.png`
- `local-inputs/library/lion.pro-portrait.png`
- `local-inputs/library/bear.bazz-portrait.png`
- `local-inputs/library/panda.pixel-portrait.png`
- `local-inputs/library/tiger.moto-portrait.png`
- `local-inputs/art/Cat.png`, `Lion.png`, `Bear.png`, `Panda.png`, and `Tiger.png`

Leopard has no matching Strix library image in the supplied 36-file set; its native GLB materials and silhouette were retained without an external design reference. The generators inspected were `native/art/felines/build.py` for Cat/Lion/Leopard/Tiger and `native/art/round/build.py` for Bear/Panda. Those create connected-character meshes, with seated thigh/foot geometry joined into the source skin.

## Contents

- `build_mobile_lower_bodies.py`: reproducible Blender 4.5.8 importer/exporter, restricted to these private output files.
- `assets/*_mobile.glb`: isolated action variants; inputs remain untouched.
- `runner.gd.patch`: proposed `_leg_names()` mapping only. It is not applied.
- `proof/`: small Godot 4.5.1 Metal project and screenshots from the six actors at idle, walk, launch, and block.
- `rig-inspection.json`, `components.json`: inspection notes used to identify the source lower-body components.

## Rebuild and proof

From any working directory:

```sh
OMP_NUM_THREADS=2 OPENBLAS_NUM_THREADS=2 \
  local-inputs/toolchain/Blender.app/Contents/MacOS/Blender \
  --background --python \
  native/experiments/moving-rigs/build_mobile_lower_bodies.py

local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot \
  --headless --editor --path \
  native/experiments/moving-rigs/proof \
  --import --quit

OMP_NUM_THREADS=2 \
  local-inputs/toolchain/official/Godot.app/Contents/MacOS/Godot \
  --path \
  native/experiments/moving-rigs/proof \
  --quit-after 240
```

The proof app emits one PNG per actor/action under `proof/proof/`; it is only a smoke test, not a final art acceptance scene. The imported skeletons show the six appended leg joints (28 joints on felines, 29 on Bear/Panda) and the runner mapping can resolve the names.

## Review blocker

The emitted GLBs are **not ready to integrate**. Godot 4.5.1 imports the new joints and the source component weights reference them, but my proof rotation sweep produced byte-identical screenshots across idle, walk, launch, and block. Cat/Lion lower-body bind pose also loses the visible thigh/foot silhouette in the proof render. This points to an unresolved skin bind or renderer pose application problem. The runner mapping is only a proposal until that is fixed and visually verified with the real runner `perform()` loop.

The initial geometry-only attempt was rejected after render review because it sat inside the old seated limbs. The current generator instead classifies complete disconnected source sculpt components, but the Godot result still fails. Review the assets only as diagnostics, not finished character work. No source project or original GLB was edited.
