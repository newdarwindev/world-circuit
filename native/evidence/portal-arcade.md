# Portal Arcade live board

The reader uses the original 480×202 `#game` canvas and reads the game state for Frogfall, Last Light, Quiet Circuit, and Twin Comets. Camera Tag is a separate guest experience and returns `null`. Preview is `ready`; practice, cabinet, and yard runs are `play`; pauses and result screens are `paused` and `finish`. Ballots and other non-board screens return `null`.

One ordinary way to move the readout is to practice Frogfall and hop from pad to pad; the frog and remaining stars move with the board. Last Light marks lamps as they are lit, Quiet Circuit follows the current tile orientations and connected route, and Twin Comets moves the selected rings toward their visible targets. In a cabinet yard, placed blocks and the route runner are read from its existing deterministic cells.

All emitted coordinates use the canvas's logical dimensions. Animation uses the game's existing `clock`; the reader does not advance time or alter game state.
