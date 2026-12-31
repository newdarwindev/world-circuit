# Stage B ledger review

Scope: current `src/core/persistence/ledger.js` at SHA-256 `7e873a7eac116663a2b03ab3ad5dffa4395721ac484e373caf174bdd95c9c50b`. This review covers the Windowball Circuit court lifecycle and durable journal behavior. Portal recipe behavior was outside this review.

## Findings

No defect reproduced in the checked cases. The synthetic probes cover two separate tabs committing valid Circuit wins, duplicate delivery and changed-fact conflict, malformed match summaries, reset interleaved with a finish, retirement of prior-generation patch rows, RC1/unrelated-key preservation, and rejection of a stored match whose `courtStart` makes its timed result invalid.

The implementation reduces distinct run IDs into two journal rows and two court counts while awarding the Windowball badge once. Replaying the same persisted run leaves one row and one count. A durable reset fences the interleaved old-generation finish and removes its row; RC1 and unrelated keys remain.

These checks use Node and a synthetic Storage implementation. They do not establish browser storage-event scheduling or physical play behavior. Existing `tests/stages/venue.test.js` separately covers circuit tie deadlines, side-rally bounds, and classic/circuit outcome rules.

## Run

```sh
node --test tests/conformance/stage_b_review.test.js tests/stages/venue.test.js
```

Result at review time: 12/12 passed.
