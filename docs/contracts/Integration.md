# How a World Circuit visit works

## One mode, two entry points

The builder reads a reviewed eight-item catalog. It fails if mode IDs, titles or child lists drift. The hub embeds each game once. The eight independent pages receive the same game source, a local seed and a clock. There is no award ledger in a practice file. The host uses a single sandboxed child for a normal visit and retains the Portal caller when opening its Camera Tag guest. A mode uses only its frame's simulation state. The registry resolves cross-mode play.

The RC1 documents and original fingerprints remain under `reference/`. The source archive retains the exact extracted RC1 game in each unselected lane. Stage A selects the revised Camera Tag source and seven unchanged game sources. Its build adapter applies the shared runtime to all eight. The game name and version remain stable for the RC1 profile. The additional rules digest identifies the simulation, transport and input code used for replay.

```text
index.html · accessible controls, doors, score and recent games
  → host.js · registry, visit, suspension, focus and return
      → schema.js · IDs, routes, data checks, checkpoint checksums
      → namespace per game document
          → clock.js · fixed-step GamePlugin, RNG and samples
          → controls.js / dialog.js · input, capture and focus
          → mode code + observer · simulation, victory and loss
          → bridge.js or Camera Tag adapter · start, cancel, finish
      → attempts.js · binding and result acceptance
          → ledger.js · append, reduce and refresh on storage events
          → recordings.js · save, watch, compare and report
      → progress.js · labels and history
```

See `src/core/runtime/plugin.d.ts` and `types.d.ts` for the interface and data types. The executable guards are JavaScript. The declaration files document the interface. An independent TypeScript pass requires an available compiler.

## Clock and input

Local play advances at 60 simulation ticks per second. A bounded number of steps per animation callback avoids a single unbounded catch-up loop. A hidden host pauses. Control actions carry a tick, sequence, frame and seat. The engine releases held keys on pause. A recorded pointer uses normalized coordinates. Text fields such as the Portal toy description are excluded. The Portal adapter stores a recognized local toy token and compact parameters.

Recordings store the seed, mode/version, rule digest, ordered actions and events, terminal data, and an initial, periodic and terminal sample of selected game state. A repeated attempt in a visit uses a separate result ID. A recording from a later attempt can replay the earlier attempts needed to reconstruct the visit. The cabinet checks the actual replayed terminal tick, score, outcome, event order and checksums of the observed state. A checksum match covers the recorded projection of state. It does not certify every rendered pixel. The host ignores result messages while watching a recording.

## Persistence

The host uses a fresh page nonce and monotonically increasing ID counter. A retry retains the entry and takes a new run ID. The result ID derives from that run. A guest or practice visit cannot grant a standalone badge. A qualifying unassisted win grants the mode's badge once. All eight grant the circuit frame. Scores, history and court statistics are reduced from accepted facts. The lobby retains the last twelve standalone results.

A previous save supplies an immutable base. New accepted results use independent journal keys with a read-back check. Two writers may propose the same next revision. The visible revision counts unique, nonconflicting applied facts. Duplicate or conflicting deliveries cannot award again. A verified reset marker changes the generation before old rows are retired. A tab receiving the reset cancels the previous visit. Read/write failures surface as session-only state. Interrupted cleanup leaves previously fenced rows ineligible. A persistent store still has a finite capacity.
