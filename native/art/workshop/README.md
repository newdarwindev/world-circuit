# Editable character review scenes

This set of 17 native Blender files comes from the 15 full-detail release GLBs and the separate Owl and Frog portrait variants. Each scene retains the animated armature, materials and editable mesh or bone-parented parts. The neutral review set has a seat or plinth, two cameras and three area lights. Source textures are packed. A saved review scene contains the base performance. Room effects, additional groom geometry, head extraction for portraits, the wardrobe system and live motion layers run separately in Godot.

## Rebuild

From the source root, set BLENDER to the local Blender 4.5.8 executable. Use a scratch copy. Running this command rebuilds the output folder and replaces its review files.

```sh
python3 -B native/art/workshop/run_review.py
```

The wrapper runs Blender offline and limits each job to three CPU threads. Files appear under private/dec31/atelier/workshop-rc8 with a relative manifest and a proofs directory. Each proof is rendered from the reopened scene at frame zero, 384 × 480 with eight Cycles samples. The release ZIP uses the same basenames and proof paths. The manifest points back to the source GLBs relative to the Git source root. Generated Blender byte hashes can vary between saves.

## Verification

The importer disables its display-only bone sphere before the collection is assembled. A first render exposed that object in front of the character. The final check requires the imported triangle count to equal the GLB, and each character mesh to use a material and a rig link. It accepts both the skinned meshes and Ganesha’s named bone attachments. The reviewer projects character vertices into the primary camera at frame zero, verifies the bounds, and checks the eight-second Take, cameras, embedded images and absence of external libraries and scripting text blocks. The alternate camera is for manual inspection. Full-animation contact and turntable checks live in the Godot test suite.
