# Studio room windows

`native/project/casement/casement.gd` builds a beveled inset and two landscape planes inside the right bookcase. The main set owns it, so the same geometry is visible to the alternate camera. Full detail adds the animated atmosphere shared with the portrait stage. The full 15 palettes use six opaque mesh instances and 742–942 triangles. The low-detail insert uses a vertex gradient, four instances and 442–586 triangles. These counts describe submitted geometry. The renderer can add passes.

Run the file below from the extracted source root with the Godot 4.5.1 engine path in GODOT. Use a fresh output file.

```sh
"$GODOT" --headless --path native/project -s "$PWD/native/art/casement/geometry_qa.gd" -- --out "$PWD/casement-geometry.json"
```

The check builds all 30 configurations. The rendered checks include the survey and camera recovery fixtures. In a tight camera crop the window can disappear behind the actor or device.
