# Zoo Shift live board

The reader uses the active `#arena` element as its coordinate board and derives every emitted extent from the live scene DOM. It covers Hot Potato Pipeline, Desk Raid, Signal Jam, and Deadline Duel in play, paused, and finish phases. Its state input is limited to each mode's public `observe()` snapshot; it does not read private mode locals such as the courier seat, job queues, or completion arrays directly. Menu and intro screens return `null`; the reader excludes modal text and controls that do not depict the game scene.

One ordinary way to move the readout is to play Hot Potato Pipeline: steer to a highlighted desk, pick up the parcel, then carry it to the next desk. The courier, pickup/drop destination, and parcel should change position or style with the live board. The other activities expose their actual desk/pad states, visible signal symbols or rooms, and duel tracks, gates, and parcels.

The geometry follows responsive DOM bounds, so element extents change with the browser layout. Signal Jam only exposes the symbols visible in its current reader/receiver view; it does not reveal the hidden code. No status text is copied into the readout.

For integration, install or call the observer only after the game's lexical initialization has completed. The reader returns `null` on menus, between mode setup and scene creation, or when a public snapshot is not initialized yet; the stage should treat that as a normal empty frame, not a failure. Its snapshot call is guarded so pre-init state cannot escape as a board-render exception.
