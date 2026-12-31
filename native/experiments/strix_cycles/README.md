# Strix Blender Cycles proof

Rendered from the existing project asset at
`$HOME/work/world-circuit-20261231/pilots/pilot19/project/cast/owl.glb`.
The isolated render uses Blender 4.5.8 LTS, Cycles CUDA, 16 samples, and a
768 × 768 frame. The Python scene script enables only non-CPU Cycles devices
and exits if Blender cannot enumerate a GPU.

## Reproduction

On Strix, run `~/work/world-circuit-20261231/blender-cycles/run_cycles.sh`.
The render container is non-root, network-disabled, read-only at the root,
limited to two CPUs, 6 GiB memory and 128 processes, and uses the Docker CDI
GPU selector `nvidia.com/gpu=all`. It mounts only the Blender workspace and
the single source GLB. Blender and the dependencies are already staged in the
workspace, so rendering does not fetch packages.

## Captured evidence

- Blender archive SHA-256: `8cc3997ca2148a43187ca625f150b41bd3ef7c2991988725a34b46cbf25ba82f`
- `dependencies.sha256` pins the small set of extracted X11/OpenGL runtime `.deb` files used by the Ubuntu base image.
- Source owl GLB SHA-256: `5094abf154289277a5b7e7ee4ba72628da924f92a9928c667d44208e342cb09a`
- Cycles reported `NVIDIA GeForce RTX 3070 Ti Laptop GPU` as CUDA enabled.
- Cycles reported the Intel CPU device disabled and `CYCLES_DEVICE=GPU`.
- `render.log` records a completed 16/16 sample render and the saved PNG.
- `owl_cycles.png` is the rendered image; `owl_cycles.blend` is its project.
- PNG SHA-256: `09b21f648f7af195b2e79211a0057a29755209be31c89603282174f0bb2edd20`
- Blend SHA-256: `43d616c3b041c2eedf189163ee3496ccc13618f025ad0fc5363bd8769d3a46c9`
