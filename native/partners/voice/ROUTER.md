# Directed voice command router

`native/project/floor/voice_router.gd` is a pure bounded resolver. It does not
capture audio, run ASR, show UI, or execute game actions. Feed it either exact
adapter fields (`resolve_intent(action, target, "recognizer")`) or typed/palette
text (`resolve_phrase(text, "typed")`). Both paths accept the same closed
English command families.

The host should refresh focus context with `set_focus(seat, station, scored,
now_ms, revision)` and select one routing policy:

- `set_mode("focused")`: route to the current focused station.
- `set_mode("named")`: require a station or animal binding created with
  `bind_named_target(name, seat, station)`.
- `bind_seat_station(seat, station)` then `set_mode("seat", seat)`: bind a
  player's commands to that station. Use `set_seat_scored(seat, scored)` for
  per-seat score state when the seat differs from focus.

Category turns are explicit: `switch_category("show")` returns its bounded
target choices. Submit the selected target with `resolve_phrase("deck")` or
`resolve_intent("target", "deck")`; another `switch_category(...)` changes the
active category. A result with `status="dispatch"` contains `action`, `target`,
`seat`, `station`, and `confirmed`. A result with `status="confirm"` contains a
short-lived `ticket`; pass it to `confirm(ticket, yes, now_ms)`. New input,
focus changes, routing changes, expiry, or a negative answer invalidate a
pending ticket.

Phrase matching is exact after basic English punctuation/case normalization.
Multiple commands, unsupported action/target pairs, unbound names, stale focus,
and stale confirmations return `status="rejected"` with a reason.

## In the game

The set now uses `floor/cue_desk.gd` to bind both displayed animals and the
left and right screens. **Controls → Voice and actions** opens the same panel
from the stage or the Stean header. The microphone starts disabled. You can
always type a complete English cue or browse the action groups. A bare
“show” opens target selection and performs no action. With opt-in capture,
hold the mapped key (V by default) or right shoulder, or tap Listen for at
most four seconds. Listening pauses during synthesized dialogue and quiet
practice. No transcript or audio is sent to a fixture.

In a rehearsal the player can request **apply amber**, **discard draft**
and **restore blue** in time order. The desk sends a bounded intent and
a request number to the original local seat. Its matching event returns
through the workstation before the game asks Paper Bay to use its own
controls. Only confirmed fixture state updates the revision. The most
recent command number cannot be replayed or applied to a new seat. An
earlier cue requires restarting the fixture. Scored play keeps its seek
lock. A scored handoff requires a separate six-second confirmation that
expires if the seat, operator, scene or device changes.

`qa/voice_room.gd` accepts `--normalized` plus a JSON path for offline
verification. Supply objects named gesture, category, apply, discard and
restore with the recognizer's `match`, `action`, `target` and `confidence`.
The fixture must contain no audio or transcript. Without this argument it
uses synthetic command pairs. The test drives the original browser fixture
in a rendered offscreen room with the Dummy audio driver. It does not test
room acoustics, permissions, accents or real microphone hardware.
