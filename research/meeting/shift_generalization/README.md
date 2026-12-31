# Signal Jam generalization study

This is a bounded, game-only study against the actual `Session` and `Shift` handlers. Run it from the repository root with:

```sh
godot \
  --headless --audio-driver Dummy --single-threaded-scene \
  --path native/project -s res://qa/shift_generalization.gd
```

The runner writes `report.json`, `model.json`, `validation.json`, `heldout-replays.json`, `replay-verification.json`, and `summary.csv` beside this file. The checked-in `heldout-replays.json.gz` decompresses to the exact generated JSON. `heldout-replays.json` stores the public observation, legal actions, selected action, acceptance, score and error count for every decision. The replay-verification file records the seed, matching decision counts, and exact trace comparison result.

## Split and learner

The fixed split is training seeds `130000–130099`, validation seeds `140000–140019`, and held-out seeds `970000–970019`. The held-out cohort was chosen before evaluation and is disjoint from both earlier cohorts. No held-out labels update the model.

Each training episode is a real Signal Jam route. The demonstration remembers the sequence only as it appears in the public reveal, then labels each offered legal symbol action by whether it equals the publicly revealed symbol for that step. The learner is a two-parameter logistic model with the factorized feature `candidate action symbol == public revealed symbol at current step` and a bias. It sees no concealed sequence or private answer table. Its compact model is in `model.json`.

The sample-efficiency table refits the model after 1, 5, 10, 25, 50 and 100 training demonstrations and evaluates each checkpoint on the same 20 validation seeds. This is a deliberately narrow relational imitation task: one demonstration contains many labeled action examples, and the feature already expresses the public comparison being learned. The result does not establish broad or human-like learning.

## Results

The recorded run passed all four QA checks. All 100 training rehearsals reached the Signal Jam break and yielded 6,800 legal action examples. Validation was 20/20 at every checkpoint, including the one-demonstration checkpoint. On the untouched 20-seed cohort, the learned Signal policy completed 20/20 full practice circuits. A separately labeled direct public-equality comparator also completed 20/20. Both routes used the same non-Signal rule-based controller. Each held-out run produced 14 verified game receipts and 1,825 game points; the observed game-error range was 0–2 and the decision range was 270–284.

The first held-out learner route was replayed from the same seed and its complete trace matched byte-for-byte after JSON serialization. Training and evaluation used ordinary `Session.choices()` and `Session.handle()` calls in rehearsal mode. The full-route comparison therefore measures the learner only on Signal Jam; Pipeline timing, Desk actions, Deadline behavior and the optional practice cue are rule-based. The comparator’s equal score makes clear that this study does not show an advantage over the simple public rule.

Deadline’s empirical true/false prior is estimated from public feedback gathered only in training-seed sessions. The controller uses a smoothed public-feedback prior for unseen claims. Its observation set excludes the optional slip pane added after the original study at `d9253e7`. The logged 144 false and 156 true captions are training observations, not hidden labels.

## Limits

- The model consumes one public relation feature and is effectively a small learned form of a known game rule. It is not a general-purpose policy.
- The learned policy is used only for Signal Jam answer actions. Other contest control remains scripted and is reported as such.
- Full-circuit success is practice-session game success only. It does not imply user acceptance, real-world task completion, or production performance.
- Seeds and game state remain local and synthetic. No external service, user data, device, microphone, or live action is involved.
