# The Key Keeper and the Envoy

Run `python3 -B native/tools/blender_job.py native/art/raptors/build.py` at the workspace root. Add `proof` to work in the private studio under `private/dec31/atelier/raptors/v2`. The builder writes the two Blender masters there and normally exports the GLBs into the project's cast folder. Content is generated entirely from these source curves, shells, materials and poses. The original R1 character plates and clips supply visual direction.

Each rig has 21 joints. Upper and lower wings, flight tips, eyes, brows, eyelids, the lower bill and body have separate controls. Owl rests one wing on the desk and presents a card with the other. Eagle folds the rear wing behind the display and presents with the near wing. The Take clip lasts eight seconds, looping over frames 0–191 at 24 fps. The endpoints are matched at 192. The engine superimposes gaze and expression cues. The first UV channel dedicates U in [2, 3] to raised, layered feather vanes. The rest of each mesh uses the ordinary UV tile.

The evidence file records actual hashes, triangles, duration, meshes and material counts. Run the Godot survey and pose tests on the built project for the in-engine appearance and sampled transforms. Human likeness review remains separate.
