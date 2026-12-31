# Portrait sleeve and hand fit candidate

This isolated builder is forked from the approved sleeve contract and writes only its six candidate GLBs and six Blender proofs under `private/dec31/atelier/atelier_paws/`. The existing RC7 project and `native/art/regalia/paws` remain untouched.

The standard, frog and elephant palettes keep the same 14 material names and the same output filenames (`left.glb`, `right.glb`, plus `frog-*` and `elephant-*`). Original shoulder, elbow and wrist coordinates are unchanged. The screen-right hand now has an open, side-readable greeting with four fanned fingers and an open thumb; its fingertip geometry remains below z=1.40 m. The left wrist and palm are fused with curled digits, with index/thumb contact around the fixed bead center `(-0.438, -0.408, 1.345)` m. Turned layered cuffs and shallow sleeve folds add cloth depth.

Run from the workspace root: `umask 077 && python3 -B native/tools/blender_job.py native/art/atelier_paws/build.py`. `manifest.json` contains exact per-file triangle, bounds, material, URI and degenerate-triangle counts. Latest six exports have 19,552–20,760 triangles, zero degenerate triangles, one mesh each, all 14 required material names, and no external URIs. The right hand maximum z is 1.3836 m.

Proof renders are `pair-proof.png`/`pair-proof-angled.png`, `frog-proof.png`/`frog-proof-angled.png`, and `elephant-proof.png`/`elephant-proof-angled.png` under the private output directory. The angle captures show the raised fingers spread in side profile; the front captures show the unified bead-grip silhouette.
