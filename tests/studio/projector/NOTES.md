# WCProjector helper

`src/studio/projector.js` is a standalone dependency-free script. It installs `globalThis.WCProjector` in browsers and also exports the API through CommonJS for the Node math tests.

```js
const projector = globalThis.WCProjector;
const batchProgram = gl.getParameter(gl.CURRENT_PROGRAM);
const layer = projector.mount(gl);
const screenQuad = projector.project(vp, worldQuad, rect);
if (screenQuad) {
  layer.draw({source:canvasOrImageBitmap, version:frameVersion, vp, quad:worldQuad, id:0});
  // caller can rebind batchProgram; draw also restores it automatically
}
const texel = projector.uv(screenQuad, pointerX, pointerY);
projector.flat(ctx2d, canvasOrImageBitmap, screenQuad);
const stats = layer.stats();
layer.destroy();
```

`worldQuad` uses four `[x,y,z]` points in TL, TR, BR, BL order. `vp` is a column-major WebGL matrix. `rect` is `{x,y,width,height}` with top-left screen coordinates. `.project` returns a four-point screen quad; it returns `null` for a quad wholly outside the clip volume, behind the camera, degenerate input or invalid arguments. Partly clipped points remain outside the rect and are clipped by the WebGL viewport or Canvas surface. `.uv(screenQuad,x,y)` returns `{x,y}` normalized source coordinates through the inverse projective map, or `null` outside the quad.

`.draw` returns `true` after a successful draw and throws on invalid inputs or a destroyed helper. Canvas and ImageBitmap source coordinates are top-left-origin (`v=0` at the top); upload disables and restores `UNPACK_FLIP_Y_WEBGL`. A borrowed `{texture, vp, quad, id}` argument is a same-context WebGL texture with bottom-left origin (the expected render-to-texture orientation); the helper flips its UVs. Borrowed textures are never uploaded or deleted and do not change `textureBytes` or `uploads`. IDs remain bounded to 0, 1 and 2.

The helper retains one reusable texture handle per source ID and only re-uploads when the version, source object or bounded dimensions change. Oversized sources are downscaled to fit within 1024×1024. Textures use clamp-to-edge and linear filters without mipmaps, so NPOT Canvas/ImageBitmap sizes work in WebGL1. `stats()` reports logical RGBA texture bytes, successful source uploads, WebGL draw calls, triangles, owned texture count and destroy status. `flat()` returns the number of Canvas2D triangles and uses an 8×8 tessellation; it clips every triangle to preserve the projective mapping, and its counts are not included in the WebGL helper stats.

Each `draw()` leaves the depth-test state untouched, temporarily disables culling, configures standard alpha blending, and restores blend/cull state, current program, active/bound texture, array buffer and the two attribute-array states it uses. `destroy()` is idempotent, deletes the owned program, buffer and source textures, resets `textureBytes`, and never deletes borrowed textures.

## Checks

```sh
node --test tests/studio/projector/math.test.cjs
umask 077
python3 -B tools/browser_slot.py python3 -B -u tests/studio/projector/browser.py --out tests/studio/projector/results/run01
```

The Node tests cover column-major identity/perspective projection, offscreen clipping, top-left screen mapping, perspective-inverse UV, horizontal orientation reversal and flat-mesh clipping. The offline stock-Chrome fixture uses NPOT quadrant colors to check source orientation, borrowed texture bottom-left orientation, perspective quad rasterization, version-based texture reuse, size bounds, texture-slot validation, caller-state restoration, clipping and cleanup. The browser fixture passed with zero network requests or browser/console errors in Chrome 159.0.8154.113; WebGL stats were 3 source uploads, 5 draw calls, 10 triangles, and 0 owned texture bytes after destroy. The Node test suite passed 5/5.
