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
