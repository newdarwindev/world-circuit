# Projection desk

Choose **Scenes → Open studio**, then **Scenes → Projection desk**. **Send to** cycles through **Wall + device**, **Wall only** and **Device only**. **Sources** reopens the desk. **Live cameras** stops the projection.

## Play a live game

Use **Next game** to find one of the eight originals. Choose **Play live** to steer or **Play game clip** to watch. Click, drag or scroll on the handheld screen or wall. Use **Enlarge** for small controls.

**3D board** shows the same match as a tabletop. The original game keeps time and score. Some boards appear only after setup. **Turn board** changes the angle. **Original view** restores the browser picture.

| To do this | Use these controls |
| --- | --- |
| Steer with keys or a controller | Tap the game or choose **Game keys** where available. Look for **GAME**. |
| Return controls to the studio | Press Esc, F2 or controller Back, or choose **Release keys**. |
| Pause just the game | Use **Pause** beside **Pass game**, controller Start or **Pause** in the original browser header. Choose **Play**, press Start or tap **Resume game** to continue. |
| Change hands | **Pass game** releases held inputs and pauses play until the device lands. A manual pause stays in force. Tap the game to regain control. |
| Leave the game | The browser’s **Back to hub** closes the game and returns to the projection desk. |

You can also hold the handheld’s raised D-pad and tap a face button with a second finger. Its L button switches views and Menu pauses play.

### Read the original rules on a narrow screen

With a game running, choose **Enlarge → Zoom in to read**. Use **Left**, **Up**, **Down** and **Right** to move across the game. The gold indicators mark the visible portion. Taps and drags go to that portion of the original board. Choose **Fit** to see the entire game or **Reduce** to return to the set.

## Try Monster Mimic

1. Select **Director’s Cut** on the desk and choose **Play live**. In the original game, choose **Monster Mimic → Watch Ollo**.
2. Remember the three moves. After **Your turn!**, copy them in order, one per cue. On **Regular**, aim for the middle of the timing stripe.
3. Tap the pads or use **1** Bow, **2** Hop, **3** Wave, **4** Gasp and **5** Grin. **Next pattern** adds a move.

## Play Window Ball with two seats

1. Choose **Controls → Players → Two players**. Set **Who controls the prop** to **Two operators** for simultaneous play. **Pass control** follows the holder. **One operator** stays with the **Fixed operator**.
2. Launch **Window Ball** with **Play live**. In the original **Classic Match**, click **Solo vs CPU**, press ↓ then Enter and check for **Owl / 2**. Click the court and press Space to serve.
3. Move Cat with W/S and Owl with ↑/↓. For a power shot, tap D for Cat or ← for Owl just before impact. On either pad, move vertically with the D-pad or left stick and tap A for power.

## Watch a handoff

Choose **Signal Jam** for the included 3D cinematic. Pause as the signs appear. **Inner camera** reframes the replay. **Outer camera**, where available, reframes the studio. Choose **Pass device** to move the tablet, then **Play** to see the recorded handoff and answer. **Watch again** restarts only the replay.

For your own public Director’s Cut or Zoo Shift scene, choose **Scenes → Screening room → Save public take** before leaving the scene. Back on the desk, **Your takes → Saved here** reads the local outbox. **Received** reads the local inbox. Saving does not deliver a take.

The player validates the cues and rebuilds a separate scene. Limits are 256 cues, 64 KiB and five minutes per take. Playback preserves the studio score and saved take. Replays exclude desktop images, microphone recordings and private sessions.

## Show a silent film

**Start HTTP film** plays a fixed MJPEG loop from the bundled Node server. **Hold frame** freezes the picture. **Play** reconnects. The server accepts only local connections and offers no external URL or remote desktop controls.

## Run from a prepared checkout

Use the [studio toolchain](../README.md#run-the-studio-from-source) with Godot 4.5.1, Node.js 20+, local Chromium or Chrome and the pinned Playwright Core package. Set `GODOT_BIN`, `WC_NODE` and `WC_CHROME` to existing executables as needed. Run both commands from the repository root.

```sh
sh native/launch/Play.command --check-arcade
sh native/launch/Play.command --open-studio
```

The bridge check expects 15 Camera Tag frames. The second command opens the studio. The [two-seat check](../native/project/qa/arcade_seats.gd) uses simulated controllers and touches. Physical hardware and human co-op still need testing.
