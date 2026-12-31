# Feline cast · production revision

Build all four private Blender masters and glTF exports with `python3 -B native/tools/blender_job.py native/art/felines/build.py`. Blender 4.5.8 supplies NumPy. Add `--render` for the optional render-only proof stage. The shipped GLBs are the runtime inputs. No source portraits are sampled by the generator. Their digests in the build report identify visual guidance.

`portrait.py` constructs a continuous cheek, bridge, muzzle and jaw. It evaluates 144 azimuth strips at 89 heights, paints original species markings in a wrapping UV atlas, and shapes a second UV surface for the curved cornea. The compound paw joins four digits. The Lion mantle has layered tapered locks and accent strands. Texture coordinates are standardized before mesh consolidation so that the eye and face paint stay on the first UV channel. `Take` spans eight seconds. Source triangle counts exclude the optional groom.

At full detail Godot adds sampled fur, cornea travel, aperture changes, blink coverage and highlights. The two lower detail tiers retain the original embedded paint and use simplified lids. The camera-facing look, head turn and upper-arm solver are engine poses over the clip. Engine articulation does not modify a saved match.

Run `res://qa/contacts.gd` headlessly with `-- --qa --out ABSOLUTE_DIRECTORY`. It evaluates all 192 frames at full detail. Only Lion's two planted paws, Tiger's left paw, and Cat and Leopard's right paws are measured. These are minimum full-weight vertex heights within the tabletop. The 3 mm tolerance does not measure toe pressure, elbow collisions, jaw contact, clearance with all props or real actor identity.

Rebuild lower detail versions using `native/tools/lod/build.py cat lion leopard tiger` via the Blender wrapper. Regenerate the coat files and run `res://qa/coats.gd` before accepting a new master. The stylized sculpt and hidden surfaces require human review against the supplied film and plates.

## RC7 release geometry

Values below come directly from the delivered GLBs. Authoring proofs describe the iteration when they were made. Runtime groom, eyelid shells and wardrobe meshes are separate.

| Cast | Triangles | Skin joints | Materials | Take channels | Bytes |
|---|---:|---:|---:|---:|---:|
| Cat | 65810 | 22 | 16 | 66 | 4077880 |
| Leopard | 66354 | 22 | 16 | 66 | 4267556 |
| Lion | 90714 | 22 | 19 | 66 | 4914456 |
| Tiger | 65970 | 22 | 16 | 66 | 4244888 |
