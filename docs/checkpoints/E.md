# World Circuit · RC6 · Stage E

31 December 2026 · Private review

Open **World-Circuit.html** for the game, **Circuit-Lab.html** to compare simulated players, or **PLAYTEST.html** for the illustrated guide. The lab and simulation code have no connection to live game control or saved progress. All eight practice files are byte-identical to RC5. The previous hub is preserved in **Rollback.html**.

## What changed

Each game has a bounded task, public observations, legal actions, explicit rewards and terminal checks. The offline lab compares random play, a task-specific script and a frozen learned player. Nine task variants include both Camera Tag configurations. Each specialist has its own training budget. A separate paired circuit exercises eight visits per route, guest suspension and transfers. Complete decision tapes now accompany the compact report.

| Paired circuit | Wins in 64 stops | Mean fraction won | Eight-win routes | Transfers |
|---|---:|---:|---:|---:|
| Scripted | 54 | 0.84375 | 0/8 | 16 |
| Learned | 26 | 0.40625 | 0/8 | 24 |
| Random legal actions | 8 | 0.125 | 0/8 | 17 |

All 192 tapes matched on playback, including losses and draws. The 450,742 recorded decisions and response clocks produced 901,886 transitions across both passes. The same deterministic evaluation regenerated the same panorama. The first study took 23.15 CPU seconds with 137,648 KiB peak resident memory. Every route had a crossing. Scripted play cleared one of eight Lava seeds. Learned play failed all eight attempts each in Parcel Pinball, Camera Tag, Lava and Perspective Break. No promotion is warranted.

On a different set of eight earlier routes, scripts cleared two, learned and random cleared none. The earlier short route and the supplied Parcel Sprint courier benchmark have separate denominators. The latter was reported in the proposal and was not rerun. Author-designed maps and cue families recur.

## Ordinary Monster Mimic

Five independent Q tables trained on 400 episodes each. All five cleared every development pattern by the first check at 50 episodes. In 1,000 paired evaluations per strategy, the memory script and learned policy each cleared all 1,000 and random cleared none. The evaluation spans only 24 distinct held-out patterns with centered response timing. Keep the simpler memory script. All 3,000 simulated runs replayed deterministically. Native VM parity covers 20 fixture episodes, 820 transitions and three additional losses. This cannot establish human difficulty or browser timing.

## Verification and limits

- Rebuilt ten outputs and checked 29 embedded scripts. All 319 tests passed. See **Evidence/source** and the independent integrity and corruption checks under **Evidence/audit**.
- Offline Chrome drove the hub through eight wins and confirmed eight replay matches after reload. Badges and the frame persisted. This recorded run uses Quarry and a single scripted driver for both seats. Separate smoke checks exercised the eight independent files and desktop and emulated compact navigation.
- Circuit Lab matched its source data at desktop and emulated touch widths, including all 192 outcomes, 24 ball paths and individual result tables. A 360 px overflow and the Windowball goal-difference label were corrected before sealing.
- **Source.zip** includes the frozen study, full compressed tapes and reproducible commands. Run `python3 -B verify.py` in this folder for local checks. The source README documents the separate policy re-evaluation and browser commands.
- Physical-device and human co-op acceptance, performance at 16.667 ms, sustained scale, guest recording UX and full variant coverage remain open. No machine, recipient or release approval is inferred.

The next checkpoint prioritizes shared rendering, character animation and locally projected game views. The detailed lane decisions are in **WORK-REGISTER.csv**.
