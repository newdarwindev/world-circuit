# Reusable sculpted hooded coat body

Build from the workspace root with `umask 077; python3 -B native/tools/blender_job.py native/art/regalia/coat/build.py`. The deterministic Blender 4.5.8 authoring script writes the static coat to `private/dec31/atelier/regalia/coat/coat.glb`, an editable `.blend`, a compact JSON report, and a local Cycles proof. It exports no camera, light, stage, head, sleeves, hands, or bead strand.

The single tailored torso loft reaches z=.30 at the hem, z=1.008 at the shoulder seam, and a chest half width/depth of .365/.221 m. A folded rear hood reaches z=1.205. Its inner lining includes padded side bolsters that wrap the neck opening to z=1.17. The front collar makes a trimmed V ending at z=.875. Sculpted pockets have filled cloth faces under their piped flaps, plus brass tacks and topstitching. Exactly two hand-carved toggle bars are connected to split cord loops and eyelets. Hood drawstrings and shaped aglets are separate geometry.

All nine reusable material names are exactly `Coat`, `Shade`, `Light`, `Lining`, `Trim`, `Cord`, `Toggle`, `Brass`, and `Thread`. Their default palette is Lion purple with teal lining and pale blue fastenings; the owner portraits for Lion, Cat, Owl, Frog, Bat, and Ganesha were inspected as shared design guidance. Fabric and toggle materials use stock procedural bump detail; all meshes have UV coordinates and there are no external resources.

Latest local proof: `private/dec31/atelier/regalia/coat/coat-proof.png`. `build-report.json` reports 23,180 triangles, 0 degenerate polygons, 9 material meshes, and a 623,580-byte GLB.
