# World Circuit Studio · RC8 · Stage F

For the desktop candidate, extract the entire private kit. Open PLAYTEST.html for the illustrated tour. Start Play.command on macOS or Play.sh on Linux x86-64. Read [the source guide](native/README.md), [art workflow](native/ART.md), [release notes](docs/checkpoints/F.md) and [production credits](native/docs/CREDITS.md). The integrated native studio uses the preserved RC6 arcade as its gameplay source. Distribution is pending human and performance review.

The remainder of this README describes the unchanged Stage E product under Release. The optional Blender workshop and silent screening film are separate private artifacts.

## World Circuit · preserved offline edition

Open **World-Circuit.html** in the release folder and select a door. There is no server step. The eight files in **Games/** run separately for practice. The illustrated **PLAYTEST.html** explains what to try. **NOTES.md** names the build, open issues, next work and evidence limitations. Leave **Rollback.html** and the three reference files unchanged.

## Reproduce a release

From the release folder, run `python3 -B verify.py`. Use a regular Python interpreter without the optimization flag. The verifier checks every delivered hash, extracts the source into a disposable directory, verifies three preserved builds, reproduces the hub and eight independent games, parses each script and runs the local Node tests. The source archive requires no package download. Exact versions used for a particular build appear in its evidence.

After extracting **Source.zip**, from the extracted root run the commands below. The current checkpoint uses Stage E in `build.json`. Use a new output directory for each attempt.

```sh
python3 -B tools/build.py --stage E --standalone --freeze --out dist/rebuilt
python3 -B tools/source_gate.py dist/rebuilt
python3 -B tools/batch.py dist/rebuilt/World-Circuit.html evidence/check navigation compact standalone fit cast simple twins tour
python3 -B tools/browser_slot.py --exclusive python3 -B tests/stages/release_lap.py dist/rebuilt/World-Circuit.html evidence/circuit --height 940
python3 -B tools/browser_slot.py python3 -B tests/stages/map.py dist/rebuilt/World-Circuit.html evidence/map --height 940
```

The first two commands require local Python 3.9+ and Node with `node --test`. The measured toolchain used Python 3.9.6 and Node 26.13.0. Browser checks use the existing Python Playwright installation and a local Chrome executable. For the shared hub drivers set `CHROMIUM` to its absolute path if the default macOS location doesn't apply. The browser-slot wrapper serializes timing runs and limits concurrent ordinary checks. Use `tools/batch.py` for the named suites or run one driver through `python3 -B tools/browser_slot.py`. All driver output folders must be fresh. The source checks and browser tests are separate.

## Read the evidence

- `Manifest.json` binds each delivered source file and release artifact to the build. `SHA256SUMS` also seals the manifest. `build.json` records the revision, source pins, eight rule digests and standalone bytes by digest.
- `WORK-REGISTER.csv` reports the 18 package decisions for this checkpoint. `READY` only covers its stated boundary and evidence. `UNKNOWN` indicates missing observations. `BLOCKED` includes failed or unmet acceptance criteria.
- `CHANGES.csv` compares this source set to its predecessor. `TESTS.csv` links to evidence for exact runs. Read the scope before inferring coverage. Historical traces, negative tests, diagnostic failures, state-only simulations and emulated touch remain individually labelled.
- `src/core/runtime/SPEC.md` and `docs/contracts/` describe shared records, persistence and integration. `reference/design` preserves the owner's earlier fixture and decision material. Design targets can differ from a measured result.

## Boundaries

The local browser controls persistence for file URLs. A moved copy can get a separate storage area. A save warning means progress may only survive this tab. An older build may ignore newer results. Keep the old file in place to retain its browser history. Opening a rollback file preserves its executable bytes, without restoring deleted browser data.

This product contains original local gameplay and self-contained illustrations. No cloud service, private account, remote screen or public deployment is required. Device compatibility, controller ergonomics, human balance and large-scale play require their own observations.

## Stage E · Circuit Lab

Open **Circuit-Lab.html** next to the game to inspect the simulated results offline. The viewer has its own local data and no gameplay or save access. Each stop uses its own specialist.

From a freshly extracted source folder, the following checks preserve the recorded training files.

```sh
python3 -B tools/research_lab.py dist/Circuit-Lab.html
node research/bots/check-active-evidence.js
node tests/integration/mimic-parity/run-v2.cjs --check
node --max-old-space-size=384 research/qualification/circuit/tapes.cjs --check
node --max-old-space-size=384 research/qualification/circuit/evaluate.cjs --check
python3 -B tests/qualification/e-audit/check.py --self-test
python3 -B tests/qualification/e-audit/paired.py --check
python3 -B tools/browser_slot.py python3 -B tests/qualification/lab/driver.py --app dist/rebuilt/World-Circuit.html --viewer dist/Circuit-Lab.html --out evidence/lab
```

Read `research/qualification/circuit/README.md` for split definitions, reward units and tapes. For the larger ordinary Monster Mimic study see `research/qualification/mimic/README.md`. Earlier, smaller game and circuit studies live under `research/bots`. Its G08 native VM record predates the fixture status correction. The current pinned comparison in `tests/integration/mimic-parity/report-v2.json` and its runner use the byte-identical portable copy of the dev22 game source. The report retains the original provenance path. The comparison covers game state, controls and visible cue text.
