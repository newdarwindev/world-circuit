# World Circuit Studio · Private performance review

31 December 2026 · RC8 · see the full revision in Owner.html

**Keep the complete folder with the owner.** It contains the assignment key. A local owner copy can also contain private reference art. Nothing in the review posts results or accesses a service.

## View the work

Open Owner.html after extracting the entire folder. Select an artist, toggle the room and portrait performances, compare with the approved image, or inspect the turntable sheet. Video playback requires an H.264-capable browser. You can step through eight-second clips one frame at a time. The second image of an artist in a room comes from the device’s own virtual camera. The owner’s comparison page is a review surface. Live play, controls and production cameras stay in the separate native RC8 game.

All 15 room takes use the production stage and rig. These review cuts move from a room camera to a face camera at frame 72 and return at 120. Framing is adjusted for this comparison, with a final expression cue. The A/B/A director test in the production build is separate. Twelve portrait takes use the additional wardrobe, bead animation and approved portrait references. Beetle, Leopard and Otter have the R1 composition only. All clips are silent 1080p24, rendered with a fixed clock. They do not measure real-time speed.

The room capture now checks the projected image against the actual panel coordinates on every measurable shot. The RC8 Tiger take supersedes the RC7 screening in which that display was black. Both the source and the projected output are tested during controlled signal faults in the separate engine tests.

## Independent sessions

1. Keep Owner.html, key.json, Owner-art, the production evidence and the other session private. Give one reviewer just Session-A and the other just Session-B through the approved review workflow. Neither folder depends on the other. Each includes the appropriate R1 composition plates and the same 15 performances in a different randomized order. The clips use blind codes. The character species and the fictional screen content remain visible.
2. Each reviewer opens Review.html in their own folder, watches all 15 clips, compares each to its reference and assigns five independent integer ratings from 1 to 5. The optional draft is private to that session. Save draft and Open draft preserve progress even when browser storage is unavailable. Use Export scores to produce a completed JSON file.
3. With both files in the owner folder, run the following command using Python 3.9 or newer and a new destination.

```sh
python3 -B ratings.py key.json Studio-A-scores.json Studio-B-scores.json --out comparison
```

All five dimensions on each artist need at least 4 from **both** reviewers. Resolve disagreements with the owner. The validator checks codes, dimensions, revision and pair structure. It cannot prove that separate people reviewed the footage. No human scores are included.

## Visual measurements

The comparison page lets you mark the two edges of each head and a corresponding point. Compare only agreed landmarks on a matching front view. Each pair of edge points establishes a reference axis and the unit head width. The tool reports the separation of the two normalized points as a percentage of that width. Frame matching, anatomical choice and marker placement are manual. The 3% target and side and rear sign-off remain unverified. The saved measurement is a diagnostic record. Neither a score nor a distance grants release approval.

## Reproduction

The companion source lives under native/review. Run from the repository root, using the sealed RC8 kit and Godot executable as in native/README.md. The work directory must be new. Use existing FFmpeg, ffprobe, Python 3.9+ and the Godot 4.5.1 release renderer. Keep the session desktop available until both frame runs finish. One GPU window runs at a time.

```sh
umask 077
export WORK="$PWD/../studio-frames"
for kind in room portrait
do
  "$GODOT_BIN" --path "$KIT/project" --resolution 1920x1080 --fixed-fps 24 \
    --script "$PWD/native/review/performances.gd" -- --qa --clean --portrait-hd \
    --performance "$kind" --out "$WORK/$kind-final" || exit 1
  python3 -B native/review/encode.py "$WORK/$kind-final" "$WORK/$kind" || exit 1
done
python3 -B native/review/prepare.py --kit "$KIT" --work "$WORK" --out "$WORK/Review"
python3 -B native/review/test_ratings.py
```

The optional --owner-art directory is local only. If supplied, the builder checks the 12 approved PNG digests against the release before copying them. The default build omits these originals. The optional --zip flag writes and tests a private archive. Image and video hashes are recorded for this delivery. Renderer, encoder and driver changes may affect media bytes. The Git archive holds the tools and clip measurements. It excludes the original private portrait sheets.
