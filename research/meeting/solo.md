# Optional solo co-op teammate

`floor/solo_partner.gd` is a proposal-only scripted teammate. It is disabled by default and handles no real application, mail, speech, device or private text. It never calls `Session.handle()`.

## Minimal room API

```gdscript
const SoloPartner = preload("res://floor/solo_partner.gd")
var partner = SoloPartner.new() # seat 1, disabled

partner.set_enabled(true)
var proposal: Dictionary = partner.propose(session)
if not proposal.is_empty() and partner.is_current(session, proposal):
    # Show this normal in-game command for player approval.
    # On approval, pass proposal.action_id through the existing room/ledger
    # path so Session.handle() journals it with proposal.source.
```

Each proposal contains its existing choice ID and label, scene/turn/seat, a state token, a short reason, and `requires_player_confirmation=true`. Recheck `is_current` immediately before applying it. A scene change, accepted event, score/owner change, or changed legal choice invalidates it. The partner only suggests one available command per call.

## Supported assists

| Mode | Scene | Proposed command | Guard |
| --- | --- | --- | --- |
| Director’s Cut | invite / ask | agree | fictional acknowledgment, player confirmation required |
| Director’s Cut | close-turn | switch-board | return the shared turn |
| Director’s Cut | pass | hand-over | partner seat currently owns the in-game prop |
| Director’s Cut | read-back | wave | named greeting |
| Director’s Cut | last | bow | named closing gesture |
| Director’s Cut | witness | confirm | A closed, B live, newer observed B frame, counter at 40 |
| Zoo Shift | conceal | receiver | partner seat owns the just-passed Deck |

Other scenes return no suggestion. In particular, hidden Signal Jam answers and Deadline Duel decisions remain with the player. Director confirmation is only proposed after the existing visible feed counters satisfy the scene’s condition.

The earlier Q learner is not used here: its synthetic state/action schema does not map to these room commands. This feature is scripted assistance, not a learned companion. The check verifies legal choices, proposal-only behavior, stale proposal rejection, feature guards, and no unsolicited action in the open studio. It does not verify a wired room UI or human acceptance.

Run silently with:

```sh
"${WC_GODOT:-godot}" --headless --audio-driver Dummy --path native/project -s res://qa/solo_partner_check.gd
```
