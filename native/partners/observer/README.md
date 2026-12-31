# Public rehearsal relay

`floor/public_relay.gd` is an independent, bounded adapter for exchanging a fictional rehearsal replay through two fixed local slots. It follows the observer's public-mode vocabulary but does not read observer frames or board geometry. It exports only a mode, seed, serial, end frame, and ordered accepted scene cues. Source labels, captions, readouts, scores, mail, screenshots, external paths, and arbitrary state are excluded.

## Operate a local rehearsal

1. In a public scored Zoo Shift or Director’s Cut scene, open **Scenes → Screening room → Start relay**. Return to the same menu for **End relay**. Updates remain on this machine. A legend in the header shows when recording is active.
2. An approved local file workflow may copy the single file `user://public-relay/screen-out.json` to the other game’s `user://public-relay/screen-in.json`. Finish each copy before replacing the destination. There is no remote launch or background transfer service.
3. Choose **Screening room → Observer** or start the game with `--observer`. The receiving game reconstructs earlier cuts from the latest complete copy. Space pauses and resumes, C changes the lens, R starts over and Escape returns. The corresponding gamepad buttons are A, X, Y and B. Reopen the observer for a new take.
4. For one local viewing, **Save public take** and then **View public take** uses the outbox slot without file transfer.

The progressive file stores one validated choice history and a list of cut ticks and event counts. A partial write, changed earlier cuts, incompatible scene or take switch will hold playback. The limits are five minutes, 240 cuts, 256 events and 64 KiB. The last supported prefix stays available when a take requires an external confirmation. Private material, nested seats, opt-in practice, retained receipts and live witness frames cannot be exported. A missing external proof may therefore stop the relay before a take ends.

## Evidence

`python3 -B native/partners/observer/verify.py` checks the five committed game-only files at both ends of the recorded exchange. It pins this run’s exact tick values and hashes. A fresh run can have different wall times and frame indexes. The observer QA summary omits the graphics adapter name. The recording used two scripted seats at the source, an offscreen renderer on a second machine and five externally copied public packets. It cannot establish a human co-op result or physical display delay.

`python3 -B -m unittest native.partners.observer.test_verify` exercises the independent verifier. Godot’s `qa/relay_tape.gd` covers 37 progressive-file checks. The later rendered `qa/relay_roundtrip.gd` deliberately skipped every intermediate file copy, then checked mid-pass motion, receipt of the complete scoring state and an unchanged host. See [late-join results](evidence/late-join.json).

## Single-packet API

```gdscript
const PublicRelay = preload("res://floor/public_relay.gd")
var relay = PublicRelay.new()
relay.setup()
var packet: Dictionary = relay.packet_from_session(room.s, next_serial)
relay.write_slot("outbox", packet)

# The parent may place a copied, approved packet into the inbox slot.
var readback: Dictionary = relay.read_slot("inbox")
var replay: Dictionary = relay.receive(readback.packet)
if replay.accepted:
    # replay.shadow is a fresh Session reconstructed by its normal setup,
    # advance and handle methods. It is not the room session.
    show_rehearsal(replay.shadow)
```

Only `inbox` and `outbox` names are accepted. Files are bounded to 64 KiB under `user://public-relay/`. The packet schema is `wc-public-relay/1`; it permits the two staged floor modes, unsigned seed/serial/ticks, at most 256 events, and fixed event keys `{seq,tick,scene,cue,after}`. Each cue must be a currently offered choice in the replaying session. The shadow replay is in-memory; this adapter never calls ledger finish/write, mail, or room/session APIs.

`receive` requires packet serials to arrive contiguously from 1, rejects duplicate and late packets, and checks mode/seed continuity. Later packets must append to the previously accepted event history without rewriting its prefix. It rejects event sequence gaps, duplicate or backward ticks, cues absent from the current scene, and scene transitions that do not match the normal game session. `reset_receiver()` starts a new file exchange. Each packet is a complete bounded replay snapshot, so a later serial can extend the same replay without requiring a live stream.

This is file interchange only. An existing local file workflow can transfer each validated outbox to the next observer inbox. The adapter does not connect machines, send files, accept player input, or claim delivery. Its replay result may contain an ephemeral shadow session whose simulated score is suitable for display; it is never copied into the live room score or persisted.

## Verification

```sh
godot \
  --headless --audio-driver Dummy --path native/project -s res://qa/public_relay.gd
```
