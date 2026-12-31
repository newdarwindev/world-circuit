# Stean · Paper Bay local fixture viewer

This package is a private, offline projection adapter for the original Workstation demo #06 player. `working-copy.html` is the pinned single-file demo with one appended script tag for `stean-bridge.js`; the original player source remains untouched. It keeps the original player’s interface, illustrations, cue timings and synthetic state transitions.

## Supported host API

The child window accepts only messages from its immediate parent using `postMessage`:

```json
{"channel":"stean.paper-bay.bridge/1","type":"action","request_id":"optional-id","action":"next_cue","args":{}}
```

Supported `action` values are `play_pause`, `next_cue`, `repeat_fixture`, `stop_run`, `open_receipts`, and `seek_cue`. `seek_cue` requires `args.time_seconds` to be an integer from 0 to 475 in five-second increments. `lock_seek` requires a Boolean `args.locked`; it disables the original scrub control and rejects both UI and bridge seeks while locked. The adapter rejects unsupported actions, malformed seeks, and unavailable controls. It does not expose setup, external commands, system services, or a general keypress API.

The parent receives `paper_bay.state`, `paper_bay.receipts`, and `paper_bay.action_result` messages on the same channel. Events describe only the visible fictional PB-01 illustration and its in-memory receipts. A file URL has an opaque origin, so outbound messages use `targetOrigin="*"`; the parent should accept events only from its known embedded frame, validate the exact channel and schema, and keep any dispatch allowlist at the host boundary.

## Included story path

`cue_graph.json` contains the 96 R3 cue beats, with a single next-cue edge between adjacent five-second frames. The original choices are presented as cue labels: Run demo; Try amber; Apply R18; explicit Skip live for the optional model gate; Change Exit; Check draft; Discard R19; Inspect; explicit Skip live for the separate staffed gate; and End input. This is an authored offline story. A Skip live choice records a synthetic zero-attempt bypass; it never opens a live path.

The useful task for an in-game projection is to replay and inspect the color-edit story, including the safe rejection and recovery. Do not present the model or staffed gates as available tasks: their original review keeps both on hold. The fixture catalog in the workshop repo is `paper-birds/1` (Finch/Reed/Moss), so it does not match this PB-01 source and is recorded only as an inspected, excluded source.

## Boundary and rights

- No network requests, workstation control, service calls, model calls, physical input, credentials, or production data are present in the adapter.
- The embedded player data is the synthetic PB-01 fixture. It reports live attempts as zero and delivery as unknown.
- Source hashes and generated artifact hashes are recorded in the sibling `stean-proof/evidence.json`.
- The source review states that live implementation and release were not approved, and that the human review has not run. This package claims no approval, no live acceptance, and no external license. Keep it internal to the private project unless rights and publication are separately cleared.

## Rebuild and check

From the World Circuit work root:

```sh
umask 077
python3 -B native/partners/stean/export_adapter.py
python3 -B native/partners/stean/export_adapter.py --check
node --check native/partners/stean/stean-bridge.js
```

The exporter fails closed if any pinned source hash or any of the 96 cue alignments changes.
