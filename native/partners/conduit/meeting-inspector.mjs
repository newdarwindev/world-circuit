import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '../../..');
const PINS_PATH = path.join(HERE, 'source-pins.json');
const WASM_PATH = path.join(HERE, 'lkl-nx.wasm');
const FIXTURE_PATH = path.join(HERE, 'perspective-break.scene.json');
const EXPECTED = Object.freeze({
  pinsSha256: 'fecb9a057aaf24b0fa0c1f7d1f7a6c7886ebb50727d828bae25a16e97aa0b575',
  fixtureSha256: 'aae5970d550805579f7567bda95a037d84ab3ca6aa44d5e16c6585d1f76d2e64',
  componentSha256: '393cecc83298004cb7cdff5db416ab5aa38b2ea35907e2e85816613223dc6de1',
  componentVersion: '0.2.0',
  memoryBytes: 262144,
  imports: 0,
  sourceCommit: 'ecfd68c4afa0559fa51e46096be38641b8dc5d3e',
  lklCommit: '81e4bf92d7b9af95ddf37b11908824e6dc3f4913',
  chromiumNxCommit: '8652bc7fdf3f26989377cf8e07c51fb3bf057a2e',
});
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const fail = message => { throw new Error(message); };

function safePayload(value) {
  if (!value || value.schema !== 'wc-conduit-handoff/1' || !['room-state', 'approved-fallback'].includes(value.inputKind))
    fail('The handoff schema or input label is unsupported.');
  if (!Number.isSafeInteger(value.frame) || value.frame < 0 || value.frame > 0x7fffffff)
    fail('The source frame number is outside the allowed range.');
  if (!['opening', 'stage', 'director-cut', 'zoo-shift', 'perspective-break'].includes(value.scene))
    fail('The source scene is not allowlisted.');
  if (!Number.isSafeInteger(value.score) || value.score < -100000 || value.score > 100000)
    fail('The score field is outside the allowed range.');
  const viewport = value.viewport;
  if (!viewport || !Number.isSafeInteger(viewport.width) || !Number.isSafeInteger(viewport.height) ||
      viewport.width < 64 || viewport.width > 4096 || viewport.height < 64 || viewport.height > 4096)
    fail('The viewport is outside the bounded frame profile.');
  if (Object.keys(viewport).some(key => !['width', 'height'].includes(key)))
    fail('The viewport contains an unsupported field.');
  if (!Number.isSafeInteger(value.scale120) || value.scale120 < 60 || value.scale120 > 480)
    fail('The display scale is outside the bounded range.');
  if (typeof value.fixtureRevision !== 'string' || !/^[0-9a-f]{64}$/.test(value.fixtureRevision))
    fail('The pinned fixture revision is missing or malformed.');
  const allowed = ['schema', 'inputKind', 'scene', 'frame', 'score', 'viewport', 'scale120', 'fixtureRevision'];
  if (Object.keys(value).some(key => !allowed.includes(key))) fail('The handoff has an unsupported field.');
  return value;
}

async function inspect(payload) {
  const [pinsBytes, wasmBytes, fixtureBytes] = await Promise.all([
    readFile(PINS_PATH), readFile(WASM_PATH), readFile(FIXTURE_PATH),
  ]);
  const pins = JSON.parse(pinsBytes.toString('utf8'));
  if (sha256(pinsBytes) !== EXPECTED.pinsSha256) fail('The approved Conduit source/revision manifest changed.');
  if (sha256(fixtureBytes) !== EXPECTED.fixtureSha256) fail('The approved Perspective Break fallback fixture changed.');
  if (pins.integration !== 'world-circuit-offline-nx-wasm' ||
      pins.sourcePackage?.integrationSourceCommit !== EXPECTED.sourceCommit ||
      pins.sourcePackage?.lklLinuxCommit !== EXPECTED.lklCommit ||
      pins.sourcePackage?.chromiumNxCommit !== EXPECTED.chromiumNxCommit ||
      pins.sourcePackage?.terms !== 'GPL-2.0-only') fail('The approved Conduit source/revision gate failed.');
  if (sha256(wasmBytes) !== EXPECTED.componentSha256 || sha256(wasmBytes) !== pins.reviewPackage?.componentSHA256)
    fail('The pinned Conduit WebAssembly digest does not match.');
  for (const item of pins.worldCircuitInputs || []) {
    const filePath = path.resolve(ROOT, item.path);
    if (!filePath.startsWith(`${ROOT}${path.sep}`)) fail('A pinned source path escaped the project root.');
    if (sha256(await readFile(filePath)) !== item.sha256) fail(`The pinned source revision changed: ${item.path}`);
  }
  for (const notice of pins.includedNotices || []) {
    if (sha256(await readFile(path.join(HERE, notice.path))) !== notice.sha256)
      fail(`A required Conduit license notice changed: ${notice.path}`);
  }
  const fixture = JSON.parse(fixtureBytes.toString('utf8'));
  if (fixture.schema !== 1 || fixture.id !== 'world-circuit.perspective-break.scene-v1' || fixture.capture !== 'none')
    fail('The approved original scene fixture is not available.');
  if (payload.fixtureRevision !== pins.worldCircuitInputs.find(row => row.path === 'src/games/perspective-break/index.html')?.sha256)
    fail('The fixture revision in the game-screen handoff does not match the pinned Perspective Break source.');

  const payloadBytes = Buffer.from(JSON.stringify(payload), 'utf8');
  if (payloadBytes.length > 4096) fail('The game-screen handoff exceeds the 4 KiB payload limit.');
  const module = await WebAssembly.compile(wasmBytes);
  const imports = WebAssembly.Module.imports(module);
  if (imports.length !== EXPECTED.imports) fail('The module requests unapproved WebAssembly imports.');
  const instance = await WebAssembly.instantiate(module, {});
  const api = instance.exports;
  for (const name of ['r03_version', 'r03_inspect', 'r03_readback', 'r03_frame'])
    if (typeof api[name] !== 'function') fail(`The approved module export ${name} is missing.`);
  if (!(api.memory instanceof WebAssembly.Memory) || api.memory.buffer.byteLength !== EXPECTED.memoryBytes)
    fail('The module memory limit differs from the approved package.');
  const bytes = new Uint8Array(api.memory.buffer);
  const versionPtr = api.r03_version();
  if (!Number.isInteger(versionPtr) || versionPtr <= 0 || versionPtr >= bytes.length) fail('The module version pointer is invalid.');
  const versionEnd = bytes.indexOf(0, versionPtr);
  if (versionEnd < versionPtr || versionEnd - versionPtr > 80) fail('The module version string is not bounded.');
  const version = new TextDecoder('utf-8', { fatal: true }).decode(bytes.subarray(versionPtr, versionEnd));
  if (version !== EXPECTED.componentVersion) fail('The module component revision does not match the approved version.');
  const inputPointer = api.r03_input.value;
  const outputPointer = api.r03_output.value;
  const resultPointer = api.r03_result.value;
  if (inputPointer <= 0 || outputPointer <= 0 || resultPointer <= 0 || inputPointer === outputPointer ||
      inputPointer + payloadBytes.length > bytes.length || outputPointer + payloadBytes.length > bytes.length)
    fail('The approved module buffers cannot hold this handoff.');
  bytes.set(payloadBytes, inputPointer);
  const status = api.r03_inspect(payloadBytes.length);
  const resultWords = new Uint32Array(bytes.buffer, resultPointer, 5);
  const inspection = {
    reads: resultWords[0], deniedWrites: resultWords[1], bytes: resultWords[2],
    boundsRejected: resultWords[3] === 1, mappingReleased: resultWords[4] === 1,
  };
  if (status !== 0 || inspection.bytes !== payloadBytes.length || inspection.reads < 1 ||
      inspection.deniedWrites !== 1 || !inspection.boundsRejected || !inspection.mappingReleased)
    fail('The original LKL I/O permission, bounds, or release check failed.');
  const copied = bytes.slice(outputPointer, outputPointer + payloadBytes.length);
  const exactReadback = copied.length === payloadBytes.length && copied.every((byte, index) => byte === payloadBytes[index]);
  const shortCapacityRejected = api.r03_readback(inputPointer, payloadBytes.length, outputPointer,
    payloadBytes.length - 1) < 0;
  const exactCapacityAccepted = api.r03_readback(inputPointer, payloadBytes.length, outputPointer,
    payloadBytes.length) === payloadBytes.length;
  if (!exactReadback || !shortCapacityRejected || !exactCapacityAccepted)
    fail('The original bounded readback check failed.');
  const destination = new Int32Array(3);
  const frameStatus = api.r03_frame(payload.viewport.width, payload.viewport.height, payload.scale120, 0, 1, resultPointer);
  destination.set(resultWords.subarray(0, 3));
  if (frameStatus !== 0 || destination[0] !== payload.viewport.width || destination[1] !== payload.viewport.height || destination[2] !== 3)
    fail('The original GX frame-size check failed.');
  return {
    schema: 'wc-conduit-inspection/1', status: 'PASS',
    message: payload.inputKind === 'room-state'
      ? 'Hermes room state passed the pinned offline Conduit LKL/GX handoff checks.'
      : 'Approved fallback fixture passed the pinned offline Conduit LKL/GX checks; no original room input was present.',
    inputKind: payload.inputKind, sourceScene: payload.scene, sourceFrame: payload.frame,
    pinnedFixtureRevision: payload.fixtureRevision, payloadBytes: payloadBytes.length, payloadSha256: sha256(payloadBytes),
    destination: { name: 'Chromium-NX Conduit Wasm inspector', componentVersion: version,
      componentSha256: EXPECTED.componentSha256, frame: { width: destination[0], height: destination[1], surfaceId: destination[2] } },
    checks: { imports, memoryBytes: bytes.length, lkl: { ...inspection, exactReadback, shortCapacityRejected, exactCapacityAccepted }, gxFrame: true },
    limits: ['Offline Wasm inspector only.', 'No Linux guest boot or full Chromium browser.', 'No GPU pixels or live capture.'],
  };
}

function fallbackPayload(fixture, revision) {
  return {
    schema: 'wc-conduit-handoff/1', inputKind: 'approved-fallback', scene: 'perspective-break',
    frame: 0, score: 0, viewport: { width: fixture.scene.board.width, height: fixture.scene.board.height },
    scale120: 120, fixtureRevision: revision,
  };
}

let payload;
try {
  if (!process.argv[2] || process.argv[2].length > 8192) fail('A bounded base64 handoff argument is required.');
  const encoded = process.argv[2];
  if (!/^[A-Za-z0-9+/]*={0,2}$/.test(encoded)) fail('The handoff argument is not base64 JSON.');
  const decoded = Buffer.from(encoded, 'base64');
  if (decoded.toString('base64') !== encoded || decoded.length > 4096) fail('The handoff argument exceeds its size or encoding limit.');
  payload = safePayload(JSON.parse(decoded.toString('utf8')));
  const report = await inspect(payload);
  process.stdout.write(`${JSON.stringify(report)}\n`);
} catch (error) {
  process.stdout.write(`${JSON.stringify({ schema: 'wc-conduit-inspection/1', status: 'FAIL',
    message: String(error?.message || error).slice(0, 240), inputKind: payload?.inputKind || 'unknown' })}\n`);
  process.exitCode = 1;
}
