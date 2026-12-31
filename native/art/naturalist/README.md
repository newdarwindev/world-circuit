# Topaz 02 · Owl alternate

This model is the Owl portrait in Studio. The room uses the R1 Owl. A second skinned mesh keeps the ordered 21-joint skeleton and eight-second Take. The bill, orbital discs, layered brows, cheek ruffs, upper tufts and chest feathers use original modeled geometry. Cuffs and folded wings are separate tools in the atelier. The eye and lid drivers and click response run in Godot.

At the project root, use Blender 4.5.8 with `python3 -B native/tools/blender_job.py native/art/naturalist/build.py`. The builder reads the included Owl portrait joint list and writes `private/dec31/atelier/naturalist-rc8/owl-naturalist.glb` for inspection. After comparing it to the portrait study, place a new export in a working copy under `native/project/assets/variants/cast/owl.glb`, then run `python3 -B native/tools/blender_job.py native/art/variants.py owl`. The levels report records each exported surface, mesh statistics, weights, joints and hashes. The delivered three meshes use 111,978, 55,989 and 27,950 triangles. Geometry approval and the blind likeness review remain open.

The full package is built from the reviewed GLBs. A fresh Blender export is an authoring operation and may have a new binary identity. Never refresh a pin in a release to make a changed mesh pass.
