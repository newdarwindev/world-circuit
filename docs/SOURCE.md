# Source and materials

The first commit is a public source snapshot of the offline RC8 build. The original sealed 31 December 2026 archive, its Git bundle and all private inputs remain separate. The published tree contains the browser engine, eight independent rule modules, standalones, circuit, Blender builders, authored glTF assets, native shaders and scenes, tests, replay tapes, game-only learning studies and measured qualification evidence.

The reference HTML files are intentional. The builder verifies the integrated RC1 file and uses it as a deterministic input. The historical release archives, machine-specific logs, duplicate nested source zip and its original package checksums are not required to compile the game. Test support paths point at this checkout. Original performance and qualification reports remain historical records. The original package verifier expects the full kit.

## Optional studio material

Studio R1 stills and corresponding silent takes were supplied separately. Their recorded hashes are retained in `native/project/plates/manifest.json` and `native/project/reels/sources.json`. Without these inputs, use the real-time room, gameplay and portrait renderers. The legacy film view needs the separate takes. If you already have an authorized kit, choose the existing project directory and verify the inputs before copying.

```sh
python3 -B tools/import_studio_media.py "$KIT/project"
python3 -B tools/import_studio_media.py "$KIT/project" --copy
python3 -B native/tools/check_assets.py
```

The command limits copies to 15 matching image and film pairs, checks SHA-256 before writing, skips matching files and rejects conflicting ones. The original files are never modified. Copied material stays outside version control.

## Provenance

| Historical item | SHA-256 |
| --- | --- |
| RC8 source archive | `7a7b4f8baaebd25de8ee3a4b8a60a09e505714c42c5bb02988c5c3676171f018` |
| RC8 complete offline kit | `44fce3559a387ed7585c5185d523cc49a60b4aff9ca9ad091e6f9e0c0184d9a1` |
| RC8 Git bundle | `f4e7cb97eb07d12253978000b5a9cb56d0450d1c29030551cabbd9ec91cc7a61` |
| Integrated browser game | `7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e` |
