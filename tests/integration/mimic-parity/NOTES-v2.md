# G08 parity recheck v2

This is a separate follow-up to `NOTES.md`; the earlier v1 report and harness remain intact. `run-v2.cjs` compares the new `research/bots/g08-mimic/fresh-parity-fixtures.json` traces to both the updated simulator and the exact inline game script in `dist/dev22/source/src/games/director-cut/index.html`. The source digest matches the fixture and simulator pin: `5c4c8be34487f8ce3916c538bfe530dadcfa6f7ae5bd1d5fd8cea19894fe85c5`.

Run from the project root:

```sh
node tests/integration/mimic-parity/run-v2.cjs
```

The complete result is `report-v2.json`. The fixture's own digest is pinned there, as are the simulator and native source digests. The run checked 20 seeded winning episodes and all 820 fixture steps: 240 watch cues, 240 response inputs, and 240 response-deadline transitions. Each step's pre/post port observation, reward, components, events, terminal result, and replay digest matched the fixture. The native VM run matched the visible watch cue, hidden recall cue, response feedback and disabled-pad state, timed advancement, final score, and `WCBridge.finish` result for all 20 episodes.

Three additional native-plus-port failures cover a wrong action, a late correct action, and no response before timeout. Wrong and late responses remain nonterminal while the response window is open; both native code and v2 port enter loss at the deadline. The wrong-action feedback reports the expected action in both. The no-input case records timeout at the deadline and ends in loss. This addresses the v1 intermediate terminal boundary and missing feedback gaps for the tested flows.

The native source runs in a Node VM with a stub DOM, deterministic RAF clock, and recording `WCBridge`. This validates the game's script state and text/control state, not browser layout, pixels, real keyboard dispatch, accessibility-tree output, hardware timing, or compositor presentation. Fixture `continue` transitions during watch/ready are modeled as source-clock transitions; advancing the next-pattern control uses the native Go handler. The fixture itself includes successful episodes only, so the three added failure cases supply separate terminal-failure coverage.
