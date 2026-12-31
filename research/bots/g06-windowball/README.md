# G06 Windowball policy study

The environment calls the pinned B snapshot's `wcRules.initial` and `wcRules.step` directly. This policy study uses the one-point `side-rally` route against the source's deterministic CPU, with no socket block. It does not use browser or input devices.

## Interface and reward

The observation exposes the reducer's public ball position and velocity, spin, venue, paddles, score, possession, focus, and terminal data. Legal control is `start`, then `{p0:-1|0|1, power0:boolean, focus:0|1}`. Seat 1 remains CPU controlled. Illegal controls are rejected before advancing.

Evaluation reports native outcome and score. The Q learner uses tabular state `(ball approaching flag, predicted intercept displacement bin, venue, public score)`, with three paddle actions. The learned policy is a small three-action contextual bandit: it chooses one contact offset (`-35`, `0`, or `+45`) once per episode and then applies the same visible-ball steering controller. The tabular state omits venue identity; the action is learned from terminal native outcome only (`win +1`, `draw 0`, `loss -1`). The direct script fixes the `-35` offset, so it is a useful check for whether the learner recovers that choice on disjoint venues.

## Reproduce

```sh
node research/bots/g06-windowball/study.js
node --test research/bots/g06-windowball/*.test.js
```

The study trains 100 episodes across Canopy, Desk, Mirror, and Lantern, then evaluates each policy on 20 held-out episodes across Cinder, Aperture, Fold, and Echo. All three policies share the same held-out venue/episode seeds; random-policy seeds are explicit. The training and evaluation CSVs retain outcomes and replay digests. The report includes Wilson intervals for win rate and a seeded bootstrap interval for mean seat 0 score.

## Current bounded result

With 100 training episodes, Q won 10/20 held-out matches, drew 10, and lost none (win rate 0.50; Wilson 95% interval 0.299–0.701). It selected the `+45` contact offset from terminal rewards, which won less often than the script’s `-35` offset. The tracking script won 15/20 and drew 5 (0.75; Wilson interval 0.531–0.888). Uniform legal control lost 14/20 and drew 6/20. The score bootstrap intervals were 0.30–0.70 for Q and 0.55–0.90 for the script. Intervals overlap; this run does not establish a reliable gap. It does show the learned option policy transfers to the four held-out venue IDs with partial success.

The 100-episode budget and four held-out venue IDs are deliberately small. Side-rally is not the 120-second standalone match, and the native opponent is fixed. Independent parent QA replay and full-circuit qualification remain separate.
