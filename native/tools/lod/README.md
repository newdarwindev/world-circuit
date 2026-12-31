# Cast LOD build

Run from the workspace root through the bounded Blender launcher:

```sh
umask 077
python3 -B native/tools/blender_job.py native/tools/lod/build.py owl cat
```

The default cast selection is Owl and Cat. Pass cast names to select a subset;
`--all` selects every `.glb` currently in `native/project/cast/`. The builder
processes actors serially. LOD1 and LOD2 are both reduced from the original cast
GLB at 0.50 and 0.25 target triangle ratios. Current outputs are skipped when
the source SHA256, builder SHA256, and output SHA256 agree with the report.

Outputs are `native/project/lod1/<animal>.glb` and
`native/project/lod2/<animal>.glb`. `native/tools/lod/report.json` records full
per-mesh and per-primitive geometry, exported triangle and vertex counts,
degenerate triangles, skin weight sums, skin joints, materials, animation
channels and duration, actual ratios, and hashes for every original and LOD.

The pipeline keeps armature weights, UV seams, all source material colors,
animation clip names, durations, and source target channels. It refuses sources
with morph targets because Blender's collapse decimator does not preserve their
topology. LOD2 splits combined meshes by material before reduction. The
decimator runs before the armature modifier; afterward the builder removes only
zero-area faces at the same threshold used by its exported-GLB check. The report
records how many generated degenerate faces were removed.
