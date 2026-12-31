# World Circuit runtime records v1

`types.d.ts` is the public typed surface. `schema.js` is its dependency-free executable validator and is available as both CommonJS and frozen browser global `WCFormat`. Records are data only: validators reject functions, cycles, DOM nodes, non-integer numbers, unsafe object keys and extra fields. Replay setup/checkpoint string values are compact alphanumeric tokens; labels, prose and markup are not record data. No field is interpreted as HTML.

## Use

```js
const check = WCFormat.validateSavePatch(patch);
if (!check.ok) throw new TypeError(check.errors.map(e => `${e.path}: ${e.code}`).join('\n'));
const json = WCFormat.canonicalJSON(record);
const digest = WCFormat.checksum(record);
```

Each `validate*` returns `{ok:true,value}` or `{ok:false,errors}`. The matching `assert*` throws `TypeError` on failure. The validator does not mutate or repair a record. The browser export and `require('./schema.js')` expose the same API.

## Identity and lifecycle

- A v1 record uses a fresh `entryId` matching `e-<32 lowercase hex>-<positive decimal counter>` and a fresh `runId` matching `r-<32 lowercase hex>-<positive decimal counter>`. `resultId` is exactly `result-` plus `runId`. A retry retains its entry ID and receives a new run ID; a repeated delivery retains its result ID.
- `Attempt` pins mode and `v1`, route, seed, attempt counter, frame and current tick. Mode IDs are the eight explicit values in `types.d.ts`; IDs are never inferred from names shown to players. `portal-guest` is only valid for Camera Tag; `side-rally` only for Windowball.
- `Result` carries two signed 32-bit score slots, explicit outcome, reason ID, assist class, qualification, terminal tick and optional Windowball summary. A summary is only valid for Windowball; a qualifying result must be a standard win. The runner remains responsible for deriving gameplay facts and progress eligibility.
- `SavePatch` is an atomic profile revision: `revision` must equal `baseRevision + 1`; duplicate application is a ledger decision. A patch qualifies exactly a standard win. Badge/cosmetic additions are unique, ASCII-sorted IDs, not presentation strings. The schema checks structure and does not write storage.
- `validateLegacyBridge` and `normalizeLegacyBridge` accept the existing `ndwc:attempt` WCBridge lifecycle envelope (`begin`, `abandon`, `finish`) and the known RC1 `ndwc:finish` Camera Tag envelope. Camera finish accepts its `mode_id`, `entryId`, `runId`, `resultId`, score, outcome and optional assist/summary fields. The adapter maps legacy `eN/rN` values to deterministic v1 IDs. Missing RC1 facts use reason `round-complete` and tick `0` unless the host supplies a tick; qualification is true only for a supplied standalone route with an unassisted win. The old envelope and camera route remain unchanged; v1 records do not weaken their checks.

## Input and event order

An `InputAction` is one normalized DOM/control event with virtual tick, consecutive log sequence, frame, seat and optional normalized target. Ticks can begin at zero and are bounded by 90,000. Replay inputs are already ordered by nondecreasing tick and `seq` starts at 1 with no gaps; the validator never sorts them. For a multi-seat tick the recorder assigns order in the runner’s fixed seat/source order before serialization.

Targets are either a narrow selector (`#id`, `.class`, `[data-wc="slug"]`, or a supported form element with `#id`) or a child-index path of 1–32 integers in 0–65,535. `select` values may be empty, numeric strings or bounded option values. `range` uses a signed integer. `menu` carries only a catalog token or safe integer; private or arbitrary typed text is not retained. Keyboard events retain normalized `code` and bounded `key` fields from a limited control-key set. Pointer events retain ID, button/buttons and normalized unsigned 16-bit x/y coordinates. The input union also supports simulation controls (`axis`, `press`, `choose`, `vote`) and seat-zero route controls (`guest`, `restart`, `return`). Axes are quantized to −127…127.

`GameEvent` has `tick`, one-based per-tick `order`, `frame`, and a discriminated lifecycle/gameplay body. Serialized records must already provide order 1…n for each tick. The validator checks sequence and event-specific fields, including result identity on `finished`.

## Replay and checksum

One `ReplayRecord` contains one mode/version and one launch setup, initial attempt, its ordered inputs/events, results and complete data-only checkpoints. A retry is represented by the restart input/event and subsequent attempt/result facts in the same mode replay. Each finished event must match exactly one result by result ID, outcome and tick. The launch setup pins a deterministic seed and rule digest. Limits are 90,000 ticks, 10,000 inputs, 100,000 events and 400 checkpoints. Checkpoint ticks strictly increase; the first checkpoint is tick zero. The fixed simulation rate is 60 Hz and RNG pin is `lcg32-v1`.

Canonical JSON encodes UTF-8 JSON with printable ASCII object keys sorted in byte order, original array order and safe integer numeric values. The SHA-256 implementation is synchronous and dependency-free, giving identical browser and Node results. A checkpoint’s `stateChecksum` hashes its `state`; `eventChecksum` hashes the event prefix ending at `eventOffset`. `ReplayRecord.checksum` hashes the complete record after omitting only the top-level `checksum` key. The validator recomputes all checksums and rejects mismatches. These checks provide deterministic integrity comparisons; they do not authenticate a record or prove that a game simulation produced it.

The contract intentionally leaves mode-specific state interpretation, actual replay stepping, result qualification, UI capture policy, durable identity allocation, storage writes and the host’s replay-retention policy to the runner/ledger.
