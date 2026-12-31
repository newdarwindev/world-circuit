# WCStudio local proof

`src/studio/studio.js` is a dependency-free browser script. Load it once, then call `window.WCStudio.mount(canvas, options)`. The returned handle stays stable through supported mode changes and context loss.

```js
const studio = WCStudio.mount(canvas, {
  game: 'G08', detail: 'near', actor: 'director', actors: ['director', 'ollo'],
  pose: 'wave', emotion: 'delighted', framing: 'medium', seed: 8
});
studio.set({ actor: 'fox', pose: 'mimic', direction: 'left' });
studio.update({ timeSeconds: 1.25, mood: 'curious', action: 'take' });
studio.setVisible(false);      // stop scheduling frames while not visible
studio.setVisible(true);
studio.pause(); studio.resume();
studio.resetStats();            // start a fresh interval sample
studio.stats();
studio.destroy();
```

`game` selects one of eight original rooms, the matching physical stage prop and default cast: G01 frog/cat at the portal, G02 courier at the depot, G03 orb at the mutation observatory, G04 owl/lion at the arena, G05 climber at the ember ridge, G06 the two strikers on the ball court, G07 a gecko/frog pair on the sky bridge, and G08 the director/Ollo on the theater stage. `room:'studio'` selects the separate pilot office with an illustrated monitor; `room:'game'` selects that game's set. `actors` or the legacy G08 `pair` field selects one to three original performers. `actor` selects the character that receives `pose`. Poses are `idle`, `wave`, `reach`, `think`, `present`, `celebrate` and `mimic`; mimic directions are up/right/down/left. `mood` aliases `emotion`; `time` and `timeSeconds` set deterministic local animation time; `action` maps a game event to a pose and mood. For G06, `playPoint:[x,y]` moves the yellow ball using normalized canvas coordinates (top-left is `[0,0]`, bottom-right `[1,1]`); `null` restores its authored default. `framing:'close'` shows the selected performer. `split:true` follows the shared split orientation and odd-pixel ownership, with one observer actor per pane and independently offset cameras; a solo cast is shown from both angles. `actorOnly:true` skips the room and defaults to transparent output. `detail` is near/mid/far; near uses three layered contact shadows, mid uses one soft contact shadow and far uses a 3×6 sphere grid with no shadow pass. `reducedMotion:true` draws one static frame until state changes. `stats()` reports the current pose, mood, room and time, actual submitted triangles and draw calls from the most recent frame, uploaded GPU buffer payload, a resident CPU geometry estimate and a CPU batch staging estimate (plain JS arrays plus typed upload copy), zero sampled texture bytes, and observed RAF intervals. Driver-specific allocation overhead is outside the estimate.

If initial WebGL creation fails, the same canvas uses a character-aware 2D renderer. If WebGL is lost after creation, a positioned transparent 2D canvas overlays the original and the same handle remains usable. `setVisible`, `hide`, and `show` control RAF scheduling; document visibility also pauses and resumes it. `resetStats()` clears measured counters without changing the scene. `renderedFrames` counts completed renders, `frameIntervals` counts RAF deltas; memory fields distinguish exact uploaded buffer payload from a conservative JavaScript-array estimate.

Run the offline capture through the project browser slot:

```sh
python3 -B tools/browser_slot.py python3 -B tests/studio/capture_release2.py
```

The release capture writes a portable 4×2 `c-release2-contact-sheet.png`, `c-release2-stats.json`, and new `c-release2-*` files. It leaves earlier evidence unchanged. It records natural frame samples and a far-detail comparison for each WebGL game scene, then checks the explicit office, pair, Beetle Monster Mimic, odd landscape/portrait split rects and actor identity pixels in WebGL and 2D, G06 ball control, actor-only transparency, reduced motion, manually hidden visibility through a synthetic page hide/show, destruction, no-WebGL fallback and a synthetic context-loss event. The screenshots and stats are local illustration and runtime evidence only, not canonical identity approval or hardware qualification.
