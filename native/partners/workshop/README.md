# Stean workshop adapter

`launcher.py` is an offline, project-local adapter for the original Stean fixture workshop catalog. It loads the pinned `fixture_workshop.py` by its verified SHA-256, calls the original `build_catalog("strix")` API, and checks the catalog digest before projecting the two World Circuit fixtures. Workshop examples are displayed as metadata and are never run.

The CLI contract is:

```sh
python3 -B native/partners/workshop/launcher.py catalog
python3 -B native/partners/workshop/launcher.py launch --stean-entry task --stean-fixture shift
```

`launch` is a dry-run unless `--execute` is supplied. The only executable target is the checked-in `native/launch/Play.command`. The selected launch arguments are fixed to `--stean --stean-entry {catalog|workspace|task} --stean-fixture {shift|studio}`. There is no URL, executable, path, shell fragment, or arbitrary workshop-command field in the input contract. A trusted local parent or workspace integration may invoke this CLI after a user explicitly chooses an item; an untrusted page must not call it or control process arguments. No server or watcher is involved.

The game uses `native/project/partners/inbound.gd` to validate the selected entry and fixture before opening Stean. The running room waits for an original Paper Bay frame, calls `fixture.launch`, and keeps the entry through `fixture.exit`. An unavailable player reports the failure and leaves the studio accessible. The rendered exercise in `native/project/qa/workshop_trip.gd` verifies the two-way trip, a paused second layer, the return click and a projected action. The CLI checks and room checks are separate from a human launch in an upstream workstation.

## Verification

Tests inject a mock process function and never open the game, a visible window, or audio:

```sh
python3 -B -m unittest discover -s native/partners/workshop/tests -v
```

The test suite requires the original local pinned workshop file. It uses only source-derived catalog methods and process argument inspection.
