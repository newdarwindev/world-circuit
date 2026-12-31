# Offline World Circuit frame probe

This small integration calls the released Chromium-NX/LKL WebAssembly study against a synthetic Perspective Break scene-and-controls fixture. It uses the real `r03_inspect`, `r03_readback`, and `r03_frame` exports. The output is a structured JSON payload for the Godot integration.

Run from the project root:

```sh
node native/partners/conduit/run.mjs
```

The runner has no arguments, network access, package dependencies, browser launch, or file-path inputs. It reads only the adjacent fixture and pinned Wasm module. It verifies the Wasm SHA-256, zero imports and fixed 256 KiB memory before calling it. Output is atomically written to `native/evidence/conduit-proof/world-circuit-wasm.json`.

## Input and output

`perspective-break.scene.json` is a synthetic fixture derived from the checked-in source board dimensions and keyboard controls. It carries a 1200 × 500 board, the 2.4 aspect ratio, split-view capability, and four requested logical display profiles. `capture: "none"` is deliberate: this is not a live game session or captured race.

The output report contains:

- fixture ID, bytes and SHA-256, board dimensions, and control notes;
- the component version, Wasm digest, import count and memory size;
- actual LKL I/O callback read count, denied write, rejected bounds request, mapping release, and exact-byte equality;
- actual GX frame dimensions and synthetic surface ID for each requested profile.

Godot can load `gxFrameResults` for logical viewport sizing and `raceNotes` for the local help overlay. This component does not provide pixels, a rendered scene, video frames or a stream. The frame query exercises the bounded GX window-size path; it is not a GPU render.

## Component and limits

The pinned 3,745-byte `lkl-nx.wasm` comes from the local Chromium-NX-LKL review package. Its inspected inputs are the partial LKL `iomem.c` source at commit `81e4bf92d7b9af95ddf37b11908824e6dc3f4913` and Chromium-NX GX `glwin.c` at commit `8652bc7fdf3f26989377cf8e07c51fb3bf057a2e`; the package records GPL-2.0-only terms. Pin hashes and included license notices are in `source-pins.json`.

The module has no host imports and runs as a bounded WebAssembly instance in the already installed Node runtime. It checks synthetic caller-owned bytes and GX size queries. It does not boot Linux, start LKL as a guest, provide an in-game browser, initialize a GPU, connect to a network, or inspect a live game.

Conduit’s actual ReaderCodec and the released Chromium-NX HTML reader were also inspected. Their `availableFixture` boundary requires the immutable R03 record, so they are not repurposed for World Circuit data. The exact R03 acceptance contract remains unchanged.
