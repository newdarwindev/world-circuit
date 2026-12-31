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
