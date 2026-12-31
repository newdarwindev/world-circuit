# Camera Tag board reader

The reader covers Runner, Director, and Local 2P role variants in both Window Sprint (`guest`) and full Classic Chase, with classic and shutter composition. It reads the current round, room furniture, active route markers, camera mount/angle, runner visibility, and shutters. Window Sprint can omit the inactive mount icons, matching the game. Board coordinates use the game's 960×552 logical drawing space on the 1440×828 canvas; no responsive page pixel bounds are baked in.

One ordinary way to move the stage contents is to play as Runner and use WASD or the arrows; Lion advances through the active gate route while the Owl camera cone and obstacles remain tied to the current round. Expected readout: the `lion` actor moves, the current `gate` changes as progress advances, and the active camera's rays turn with J/L or drag in Director play.

The fill cone is represented by bounded sampled `beam` segments clipped by the game's existing ray/obstacle function. The reader intentionally omits labels, transient toast text, decorative background, and sub-frame beam shading. It does not drive input or alter game state.
