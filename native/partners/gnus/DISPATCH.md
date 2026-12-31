# Native Gnus Dispatch view

`pack.py --out <directory>` runs the pinned native Gnus Fleet Workbench package under `emacs -Q --batch` with a temporary private HOME and synthetic `nnml` mail. It emits `gnus-pack.json` in the ignored `native/out/gnus/` area and refreshes ignored `project/partners/dispatch-pack.json`. It does not read mail configuration, open a service, or send messages. The static 22-message pack is separate from the live reviewed-excerpt service.

The pack contains eight mode guide threads and three synthetic task threads about Meetings Lab, the Stean Harbor revision review, and input evidence. The task scenarios use only animal-role names and `example.invalid` addresses. They are labeled synthetic/offline; the Stean facts derive from the local `partners/stean/export_adapter.py` model, which records R17 → R18, rejects duplicate R19, restores R17, and marks physical controller acceptance NOT RUN. The task content creates no live meetings, workstation actions, or physical-input claims.

Precomputed `summary`, subject-sorted, triage, unread-limit, and selected-article sections come from actual Gnus operations in `pack.el`. All `sections[].text` values retain native output, with Workbench annotations captured from its own overlays. The unread filter may produce an empty native view in a batch build; the empty result is retained and explicitly labeled rather than filled with invented rows. A-Z, Triage, and Unread are offline state choices after packaging; no Emacs dependency is needed during play.

`project/partners/dispatch.gd` exposes `setup(host)`, `paint(tall)`, and `act(point, tall)`. The landscape drawing area is x 0–1024, y 108–576; the tall drawing area is x 0–540, y 123–960. It creates `project/partners/mail_io.gd`, which runs each select, read, unread, focus, triage, submit, receipt, and return action through a fresh real `emacs -Q` Gnus session. The excerpt file is local input under `local-inputs/gnus/` or the path in `WC_GNUS_EXCERPTS`; it is not included in the public project. `finish()` removes the local session files. Submission is a local simulated `nnml` receipt with delivery and network disabled.

## Package provenance

- Release: `0.7.0-preview.2`
- Source revision: `e30c1036aaa9271bea6f721703dae860c5f4111a`
- Verification revision: `411a9267`
- Archive SHA-256: `c82c25de3e3955114ac83492bb616decd9cc55cace665cc1858a628a17aa4e78`
- Native manifest SHA-256: `eeaca2c6aa604ca6ffce8e8701846a61ea80584cac9a55fb5a18a521f3b44731`
- License: no license field or license file is present in the supplied package. No license is inferred or assigned; this remains a private local integration.
