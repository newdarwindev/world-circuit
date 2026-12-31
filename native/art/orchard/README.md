# Portrait sets

`native/project/portrait/orchard.gd` builds a separate architectural insert for each of the twelve approved portrait identities at full detail. A grained frame stands in front of the distant scenery, with painted mountains, water, lit skyline or flowers appropriate to the room. The weather shader uses take phase for the drifting clouds, starlight and rain. No outdoor photographs or network images are used. Reduced settings keep the original shelves.

The dressed camera is calibrated per character in `booth.gd`. Eye turns lead head movement, an elbow lift follows an anticipatory dip, and the bead strand follows the grip. The pose test replays all 192 frames in both directions. `native/tests/portrait_take.gd` additionally checks the loop seam, paused response, positive and negative reaction cues, pointer gaze and cleared tracking input. These cue tests are synthetic. Human review and camera identity approval are separate.
