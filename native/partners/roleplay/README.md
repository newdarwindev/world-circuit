# Director’s Cut · Continuity Booth

An offline, fictional coaching exercise for the Director’s Cut game area. It
uses the installed Roleplay Desk practice library as a pinned, read-only input
dependency. The exercise displays the packaged `ai-system-design` starter
scenario (revision 1) in a game-framed rehearsal view. Its prompts and sample
answers are unchanged. The in-game framing is UI copy only and does not claim
to be canonical story dialogue or change game outcomes.

## Dependency and rights

The resolved installed app is
`~/Applications/Roleplay Desk.app/Contents/Resources`. Its metadata is
Roleplay Desk 1.2.0, revision `3a103b38ba852b1b9ed9b86434d7bf3fb85b02b2`.
`codesign --verify --deep --strict` reported a valid on-disk bundle; its
signature is ad hoc and supplies no publisher identity. The app resources
include third-party notices, but no source license for the Roleplay Desk
practice module was found. Therefore this integration does not bundle or copy
that module. `bridge.py` imports it from the installed resource path at build
time and calls only `starter_sets()`. Both the module and JSON starter file
are SHA-256 pinned in the bridge and recorded in the generated manifest.

If the installed revision or either file hash changes, generation stops before
writing output. No package settings or files are changed. The bridge only
reads the version, revision, module and packaged starter JSON. It uses no
history or database APIs and creates no Roleplay Desk database.

## Build and check

From the repository root:

```sh
umask 077
python3 -B native/partners/roleplay/bridge.py \
  --resources "~/Applications/Roleplay Desk.app/Contents/Resources" \
  --out native/partners/roleplay/output
```

The generated local view is `output/index.html`; `output/manifest.json` records
dependency pins and the game bridge schema. To run the standard-library
integration checks:

```sh
umask 077
python3 -B -m unittest discover -s \
  native/partners/roleplay -p 'test_*.py' -v
```

Tests use fresh temporary directories under
`native/evidence/roleplay-proof` and remove them on exit. They verify
the installed API output, immutable scenario identity, local-only bundle,
expected 12-prompt flow, and fail-closed behavior when a dependency pin drifts.

## Godot / browser bridge contract

`index.html` is self-contained: all styles, behavior and data are inline. It
does not fetch assets, use browser storage, accept text, request microphone
access, record, upload or contact a service. It can be opened in an offline
HTML host or placed in a local browser texture/view host.

The host API is `window.WCRoleplay`:

```js
window.WCRoleplay.getState()
window.WCRoleplay.command("next")
window.WCRoleplay.command("previous")
window.WCRoleplay.command("reveal")
window.WCRoleplay.command("reset")
```

Commands return a state object, or `null` for an unknown command. State uses
`schema: "wc-roleplay-coach/1"` and includes `index`, `total`, `topic`,
`prompt`, `answerVisible`, optionally revealed `answer`, `rubric`, `sketch`,
and `complete`. After each state change the view dispatches
`wc-roleplay-state` with the same state in `event.detail`. The API exposes no
arbitrary content injection or game mutation method.

The app package and its source remain installed locally. Only the generated
game-facing HTML and manifest belong in the private project output.

## Verbatim local interview playback

`native/project/floor/interview.gd` is a read-only playback model for a
user-selected `wc-private-take/1` JSON file. The default location is
`user://local-inputs/roleplay/take.json`; callers may pass another explicit
path to `setup(path)`. A take contains an id and ordered `{role, text, ms}`
turns. Supported roles are `INTERVIEWER`, `YOU`, and an optional text-free
`OMITTED` marker. The model keeps each original turn available as
`snapshot().original_lines`; adjacent turns from one speaker can be cued as a
breath group. An omission remains a visible whole-turn marker.

The source-side opt-in selector is `source_extension.py`. It opens the local
SQLite database in `mode=ro`, displays completed short/longer row ids and
metadata only, then asks the owner to select one row. It reads that selected
record's turns and writes only to an explicitly named private output path. The
`take` kind passes exact `INTERVIEWER` and `YOU` turns in source order, plus
explicit empty `OMITTED` markers. The `question` kind passes selected
`INTERVIEWER` turns and explicit omission markers. Other roles such as prompts,
samples and answer hints are excluded. The helper never writes turn text to
stdout. Existing output is protected unless `--replace` is explicitly given.

Example: `python3 -B native/partners/roleplay/source_extension.py --kind take
--out /path/to/private/local-inputs/roleplay/take.json`. Add `--db` to select a
non-default local database. Use `--kind question` and an output named
`question.json` for the separate interviewer-only exercise. Each output uses
`wc-private-take/1` and includes a SHA-256 digest of ordered roles, times and
exact UTF-8 lines. The Godot `take_reader.gd` helper accepts only the matching
`take.json` or `question.json` kind and checks this digest before delegating
playback to `interview.gd`.

The game also includes authored fictional tutorial and solo interviewer
exercise modes. Their copy is marked separately from any transcript prologue
or epilogue. The portable selftests use only synthetic fixture data:

```sh
python3 -B -m unittest discover -s native/partners/roleplay -p 'test_private_library.py' -v
"${WC_GODOT:-godot}" --headless --audio-driver Dummy --path native/project -s res://qa/interview_playback.gd
```
