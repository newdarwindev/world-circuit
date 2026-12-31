# Cinematic intercut sources

`res://floor/insert_player.gd` exposes a small offline insert player. It can use
verified silent character reels, verified silent game highlights, or a
caller-supplied texture that is labeled `Reference still · not animation`.

Character reels are accepted only for the twelve canonical identities listed by
the component and only when their local reel manifest marks them silent, 24 fps,
192 frames, and identity-verified. Proposed concept identities are rejected.
Gameplay excerpts are accepted only from the local highlight index when it
identifies a silent 24 fps, 192-frame file with the matching SHA-256. The player
never accepts a filesystem path or URL from the caller, and all audio is muted.

A host creates the node, calls `setup(host, low_detail)`, then calls `cue(...)`.
It presents `get_texture()` on its screen and may call `pause()`, `resume()`,
`skip()`, or `fade_to_visible(...)`. `state()` returns playback and source
labels; `source_started`, `source_finished`, and `source_failed` are signals.
For a still, pass `{ "kind": "still", "texture": image, "title": "Reference" }`.
For a reel or highlight, pass `{ "kind": "reel", "id": "lion" }` or
`{ "kind": "highlight", "id": "zoo-shift" }`.
