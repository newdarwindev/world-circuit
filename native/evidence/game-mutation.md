# Game Mutation board readout

Reads the existing 800×500 workshop canvas scene and current `run` state for Parcel Pinball, Lantern Relay, Bridge Parade, and Stack Garden. Variants are `parcel-pinball`, `lantern-relay`, `bridge-parade`, and `stack-garden`; the phase reflects the current round (`ready`, `play`, `paused`, `watch`, or `finish`). It reports the drawn gates/rails, lamps and carried parcels, safe/selected bridge lanes, planter stacks, crane cargo, and Owl position from the original rules and render formulas. It does not add game objects or interpret the aside HUD as board geometry.

Move left or right during ordinary play; the readout should move Owl, the selected lamp or lane, or the crane/parcel with the existing canvas. Launch a parcel, light a lamp, step a lane, or drop a block and the board objects should follow the same live state. Practice and mutated rounds keep their original mechanics.

The source exposes these four boards through the outer game scope. No Quarry/Orchard surface is part of Game Mutation.
