# World Circuit Gnus integration

This capsule runs the actual native Gnus Fleet Workbench from the local
`0.7.0-preview.2` private offline pilot. It starts a fresh `emacs -Q --batch`
process, creates one local `nnml` group from six built-in fictional World
Circuit messages, attaches the Workbench to the native summary, and exports
the Gnus summary and article buffers as UTF-8 JSON. It uses no account, real
mail, network source, browser, or saved user profile. Gnus delivery functions
are blocked by the Workbench's own offline lab setup. The temporary private
home is removed after each run.

## Run and consume

From the project root:

```sh
umask 077
python3 -B native/partners/gnus/run.py \
  --out native/out/gnus/capsules/run01
```

The only output is `gnus.json` in the requested directory. The target must be
inside `native/out/gnus/capsules/`; the script refuses paths
outside that proof root. Python uses only the standard library and the local
GNU Emacs executable. No general Lisp or shell command is accepted from the
game.

API schema is `world-circuit.gnus.v1`. Read `sections` in display order. Each
item has a fixed `id`, `label`, `kind`, and real rendered `text`. Article items
also carry `thread_id`, RFC Message-ID, optional parent ID, and the Workbench
article header. The studio can select these built-in IDs:

| ID | Content |
| --- | --- |
| `summary` | Gnus summary with Workbench row annotations |
| `wc-controls` | World Circuit controls message |
| `wc-controls-reply-1` | World Circuit controls reply |
| `camera-tag` | Camera Tag sightline message |
| `camera-tag-reply-1` | Camera Tag sightline reply |
| `director-cut` | Director Cut review message |
| `director-cut-reply-1` | Director Cut review reply |

The emitted JSON lists `ui.selectable_ids` explicitly. It includes only six
synthetic messages whose authors use `example.invalid`; their reply and
thread relationships are loaded into real local Gnus. The summary and article
text are captured from native Gnus buffers after Workbench annotations attach.
Article whitespace is reflowed for the studio display because batch Emacs has
no visible window to choose a terminal width.

## Pinned package and license status

The vendor directory is an extracted, unchanged copy of the locally staged
archive `Gnus-Fleet-Workbench-native-0.7.0-preview.2.zip`. Its archive SHA-256
is `c82c25de3e3955114ac83492bb616decd9cc55cace665cc1858a628a17aa4e78`. The
package manifest pins source revision
`e30c1036aaa9271bea6f721703dae860c5f4111a`; the corresponding private pilot
verification revision is `411a9267`. The manifest SHA-256 is
`eeaca2c6aa604ca6ffce8e8701846a61ea80584cac9a55fb5a18a521f3b44731`.
`run.py` verifies the manifest and every listed file before launching Emacs.

The supplied archive has no license field and includes no `LICENSE` or
`COPYING` file. This private local integration records that status and makes no
license inference or redistribution claim. Emacs/Gnus are the separate local
runtime; their license does not resolve the Workbench package's missing
license declaration.

## Validation

Run the bounded offline smoke check with:

```sh
umask 077
python3 -B -m unittest discover -s \
  native/partners/gnus/tests -v
```

The tests invoke the real `-Q --batch` path with synthetic fixtures, exercise
read/unread, focus, triage, local submission and receipt history, and check
controlled invalid input. Test output stays below ignored `native/out/gnus/`.

## Local reviewed excerpts and in-game service

`project/partners/mail_io.gd` starts one asynchronous Python request at a time.
Each request verifies the local Workbench package and launches an isolated
`emacs -Q --batch` Gnus session. There is no stub mode: missing Emacs, package,
or excerpt input reports an unavailable service.

By default, the service reads the owner-managed file
`local-inputs/gnus/reviewed-excerpts.json` at the repository root. Set
`WC_GNUS_EXCERPTS` to use another local file. The file must follow
`wc-reviewed-excerpts/1`:

```json
{
  "schema": "wc-reviewed-excerpts/1",
  "threads": [
    {
      "id": "thread-1",
      "subject": "Reviewed conversation subject",
      "messages": [
        {"id": "message-1", "from": "Eagle", "body": "Reviewed plain text excerpt.", "read": false}
      ]
    }
  ]
}
```

The adapter accepts only bounded Unicode plain text and stable simple IDs. It
converts IDs to temporary local Gnus Message-IDs. Commands are `select`,
`focus`, `read`, `unread`, `summary`, `triage`, `submit`, `receipts`, and
`return`. Submission imports a fixed fictional response into the disposable
local `nnml` group. It never delivers or posts a message. Gnus summary and
article text is returned to the game through a bounded JSON result. The
session, temporary profile, fixture copy, and response files are removed when
`mail_io.gd.finish()` runs. No excerpt is shipped in Git.
