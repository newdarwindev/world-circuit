# Godot cue sheet

`owl.godot-cues.json` is the deterministic, per-frame export for `owl.json`.
It contains 192 cues for frames 0 through 191 (end exclusive), at 24/1 fps.
Frame 0 is time 0; `clip_time` is `frame / 24`. Camera A is active on
frames 0–71, B on 72–119, then A on 120–191. Thus the exact cuts are 72 and
120, with no blended or interpolated cut frames.

Each cue includes the requested fields: `frame`, `camera`, `pose`, `emotion`,
`intensity`, `inset`, `actor`, and `clip_time`. `inset` is permission-gated.
The extra `media` and `permission` fields identify why an inset is or is not
visible. The source is synthetic `mock-card`; a revoked grant produces zero
inset contribution on newly exported cues and on replay. The view's normalized
rectangle, opacity, layer and contain fit remain on the take's `views` record.

Godot can load this JSON as a dictionary. Index `cues[frame]` for deterministic
seek, map the named pose and emotion to imported actor controls, and select the
named camera directly. Do not infer intermediate frames or call a model during
playback. This checked-in sheet describes the baseline fixture only. During a
live adapter session, `take_export_godot(take_id)` exports from an immutable
approved local save to `<take-id>.godot-cues.json` in the directory explicitly
provided when the stdio server was launched. The adapter never writes this
fixture file.
