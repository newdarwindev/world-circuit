# Tree Frog · alternate portrait

The 36-joint Frog is a separate green portrait sculpt. Its eyes, lids, cheek volume, raised nostrils, mouth and pale throat are modeled in Blender. The R1 actor is retained for the room and casting turntable. The portrait wears the shared tailored jacket and webbed cuffs. The throat reads as a bib from the front and some seams remain visible at its lower edge.

Run `python3 -B native/tools/blender_job.py native/art/tree_frog/build.py` from the repository root. Review `private/dec31/atelier/tree_frog/exports/frog.glb` before staging a new export under `native/project/assets/variants/cast/frog.glb` in a working copy. Run `python3 -B native/tools/blender_job.py native/art/variants.py frog` to produce the lower detail exports. The delivered levels contain 80,996, 40,542 and 20,315 triangles. `levels.json` records geometry and weight checks by file. `portrait-export.json` pins the source file, skeleton and eight-second Take. Human review remains open.
