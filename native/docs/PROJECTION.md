# Virtual production and recovery

The game shows only local game assets. The room camera, alternate camera, character portrait, recorded clips, fictional Fieldnote browser and moving playback plates all feed the in-game director. Camera 2 excludes the physical screen layer. Desktop content, accounts, the microphone and the device camera are outside the capture path.

The monitor, split view and in-film phone map positions through their visible content rectangle. With Studio Mix open, a second transform converts a hit on the monitor to the active source. A click on an inset promotes that source. The lens and playback switches have their own hit regions. They consume the click before it can reach a game underneath. Moving a game off the main monitor releases held controls and requests a pause. A pre-existing manual pause stays in effect on return. A change of lens never starts a new game.

## Camera signal

The RC7 Tiger review showed a black physical panel. A later run on Lion also lost the camera source after a forced monitor fault. The precise cause in the earlier footage is unresolved.

In the main room shot, a newly connected or resized Camera 2 feed gets a bounded post-draw check. It samples 21 × 13 interior panel positions. With the panel dark and the source still active it renews the material. A dark source causes a new offscreen target with its own camera. The game process and actor stay in place. After two unsuccessful attempts a visible message asks the player to change sources. A selection change cancels pending work. There is no repeated GPU readback once the signal is stable. This guard does not cover a later fault in a steady shot or other program sources.

The separate review capture checks every frame where the monitor has enough projected area. It records the visible sample count and signal, and includes source samples at the camera cuts. Tight close-ups without enough panel area remain unmeasured. The qualification test covers all fifteen room bindings, a black material, a completely blocked source, a persistent fault and return to the normal view. See `Evidence/Recovery` and the confidence reports for each renderer.
