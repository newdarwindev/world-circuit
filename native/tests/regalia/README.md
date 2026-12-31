# Regalia asset registry

`registry.json` records the shipped GLB SHA-256, size, topology counts, material
names, actor associations, the two authoring manifests, relevant authoring
script digests, and a snapshot of the twelve approved canonical portrait
identities. The identity snapshot is provenance only; the shipped verifier
does not read private files.

Run from the workspace root with:

```sh
python3 -B native/tools/check_regalia.py --out private/dec31/atelier/regalia/audit/quality.json
```

The verifier checks embedded GLB structure, exact file digests, triangle and
degenerate-face counts, finite position bounds and normals, packed resources,
surface and material bindings, shelf manifest correspondence, portrait
approval records, and current authoring source digests. Regenerate registry
measurements only after the corresponding authoring output and manifest have
been reviewed.
