# Offline ballot scale and conformance

Run the ordinary Node checks and write a fresh report from the project root:

```sh
node --test tests/integration/ballot-scale/ballot-scale.test.cjs
node tests/integration/ballot-scale/run.cjs
```

All voters and receipts are synthetic. This is a local CPU workload, not a live population, browser, physical device, simultaneous-player, or latency qualification. The fixture uses 2, 8, and 32 eligible seats; three deterministic seeds; four participation patterns; and three qualification categories.

## What the two workloads mean

The gameplay workload follows `13-ND-WC01-Gameplay-Review.txt` page 3 and D04: a frozen electorate, latest confirmed choice per seat in `[open, open+480)`, visible-order tie break, and a marked fallback only when no vote was cast. `WCBallot` is exercised directly for 2 and 8 synthetic seats. The `32` case runs a small reference model of those v1 rules only: the actual `WCBallot.open` rejects more than 16 frozen seats, and `WCTour.start` restricts its electorate to seat `[0]` or `[0,1]`. No runtime capacity or host support for 32 seats is claimed or changed here.

The separate qualification workload follows `15-NDWC-Qualification-Review.txt` page 5. It uses A/B/C-like fixed choice IDs, a `[0,60)` receipt window, at-least-25% valid turnout, identical-receipt deduplication, and per-seat disqualification for conflicting valid choices. Wrong round/category, ineligible seat, invalid choice, and late receipts are discarded. Ties and insufficient turnout retain a prior choice. This is a synthetic review model, not behavior implemented by `WCBallot` or a game. Its no-vote/low-turnout result intentionally differs from gameplay v1's marked fallback behavior.

Each gameplay poll is applied forward and backward; each qualification poll is replayed forward, backward, and in 17 interleaved batches. The report counts accepted/received rows plus open/close events as event counts and the largest per-poll receipt list as peak queue. It records per-workload elapsed CPU time, replay comparisons, mismatches, fixture and outcome digests, and SHA-256 pins for the actual ballot and tour sources. Timing values are observations for this one local Node process only.

Boundary checks cover opening tick inclusion, closing tick exclusion, same-seat replacement, a rotated tie, zero-vote fallback, invalid options, ineligible seats, and the 32-seat runtime rejection. The existing Game Mutation shared-ballot CPU fixture is run as a child Node process. No game HTML, hub, or runtime implementation was modified.

`report.json` is generated evidence and will contain a newly observed timing on each run. Its deterministic outcome digest excludes timing. The fixture digest is stable unless workload definitions change.

## Recorded run

The recorded run used the project-local Node CLI. It completed 6 test cases with zero failures and zero replay mismatches. Gameplay workload counts were:

| Seats | Engine | Polls | Receipts | Events | Peak queue | CPU ms |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 2 | WCBallot v1 | 12 | 18 | 42 | 2 | 2.643 |
| 8 | WCBallot v1 | 12 | 72 | 96 | 8 | 3.380 |
| 32 | synthetic reference only | 12 | 297 | 321 | 32 | 1.317 |

Qualification receipt counts for 2, 8 and 32 seats were respectively 216, 378 and 1,107 across 36 polls each. Event counts were 288, 450 and 1,179; peak receipt queues were 8, 14 and 38; measured CPU times were 0.889, 1.109 and 2.165 ms. Each group had 72 replay comparisons and zero mismatches.

Fixture SHA-256: `4bcd86f4b466f4b238e8e83d44893917168eaf5d9510938f60b11097d12251e5`. Deterministic outcome SHA-256: `5e855f6e5fe71515258a47400c7f9e51b9ef07a5ddda92a418e29ca1ea01022a`. The run pins `WCBallot` source `377d531618ab0817750451a13ad943b28dd2a6fade59bc55c5445e6f694c18d3` and `WCTour` source `fba001f7651004c770ec1d229e0e9bb48f0b9507d0acf349e7cec60a58df6453`. `report.json` contains complete per-poll outcomes and timing values.
