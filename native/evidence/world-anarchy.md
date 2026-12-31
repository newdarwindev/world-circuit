# World Anarchy board readout

Reads the live Floor Is Lava platform course from the original `s.level`, player, camera, patrol, bridge, and lava state. Variants identify the four authored rooms: `floor-is-lava-archive-perch`, `floor-is-lava-lantern-ruins`, `floor-is-lava-glacier-workshop`, and `floor-is-lava-floating-garden`. Phase is `ready`, `play`, `paused`, or `finish`. Visible shelves, markers, flags, gate, pickups, patrols, bridge spans, player, and lava surface use their current canvas coordinates and draw formulas.

Move right and jump during ordinary play. The runner and camera-relative shelf/goal positions should move together, a collected shard should disappear with the live board state, and bridge placement should appear over the current gap. Pause and resume with P; the readout should report paused and then play.

Quarry/Orchard is not emitted while its dialog is open. The exposed `WCQuarry.observe()` snapshot contains only summary values (not its 9×9 tile records, current bridge cells, or exact actor cells), so reconstructing its board would require guessing hidden state. The main platform course remains readable when that optional dialog is closed.
