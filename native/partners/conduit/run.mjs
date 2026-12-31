import { createHash } from 'node:crypto';
import { readFile, mkdir, writeFile, rename, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const here = path.dirname(fileURLToPath(import.meta.url));
const fixturePath = path.join(here, 'perspective-break.scene.json');
const wasmPath = path.join(here, 'lkl-nx.wasm');
const outputPath = path.resolve(here, '../../evidence/conduit-proof/world-circuit-wasm.json');
const expectedWasmSHA256 = '393cecc83298004cb7cdff5db416ab5aa38b2ea35907e2e85816613223dc6de1';
const sha256 = data => createHash('sha256').update(data).digest('hex');

function requireCheck(condition, message) {
  if (!condition) throw new Error(message);
}

function readCString(bytes, pointer) {
  requireCheck(Number.isInteger(pointer) && pointer > 0 && pointer < bytes.length, 'Bad label pointer');
  const end = bytes.indexOf(0, pointer);
  requireCheck(end >= pointer && end - pointer <= 80, 'Bad label termination');
  return new TextDecoder('utf-8', { fatal: true }).decode(bytes.subarray(pointer, end));
}

const fixtureBytes = await readFile(fixturePath);
const wasmBytes = await readFile(wasmPath);
requireCheck(fixtureBytes.length > 0 && fixtureBytes.length <= 8192, 'Fixture exceeds study readback bound');
requireCheck(sha256(wasmBytes) === expectedWasmSHA256, 'Pinned WebAssembly digest mismatch');
const fixture = JSON.parse(fixtureBytes.toString('utf8'));
requireCheck(fixture.schema === 1 && fixture.id === 'world-circuit.perspective-break.scene-v1', 'Unsupported fixture');
requireCheck(fixture.capture === 'none' && fixture.frameProfiles.length === 4, 'Unexpected fixture shape');

const module = await WebAssembly.compile(wasmBytes);
const imports = WebAssembly.Module.imports(module);
requireCheck(imports.length === 0, 'Study module unexpectedly imports host APIs');
const instance = await WebAssembly.instantiate(module, {});
const api = instance.exports;
requireCheck(api.memory.buffer.byteLength === 262144, 'Unexpected module memory size');
const bytes = new Uint8Array(api.memory.buffer);
const inputPointer = api.r03_input.value;
const outputPointer = api.r03_output.value;
const resultPointer = api.r03_result.value;
requireCheck(inputPointer !== outputPointer && resultPointer >= 0, 'Invalid study buffer layout');
const resultWords = new Uint32Array(bytes.buffer, resultPointer, 5);

bytes.set(fixtureBytes, inputPointer);
const inspectionStatus = api.r03_inspect(fixtureBytes.length);
requireCheck(inspectionStatus === 0, 'LKL/GX fixture inspection failed');
const inspection = {
  reads: resultWords[0],
  deniedWrites: resultWords[1],
  size: resultWords[2],
  boundsRejected: resultWords[3] === 1,
  mappingReleased: resultWords[4] === 1,
};
requireCheck(inspection.size === fixtureBytes.length && inspection.reads > 0, 'Unexpected inspection counts');
requireCheck(inspection.deniedWrites === 1 && inspection.boundsRejected && inspection.mappingReleased,
  'Callback permission, bounds, or release check failed');
const copied = bytes.slice(outputPointer, outputPointer + inspection.size);
requireCheck(copied.length === fixtureBytes.length && copied.every((value, index) => value === fixtureBytes[index]),
  'Callback readback differs from fixture');
const shortCapacityRejected = api.r03_readback(inputPointer, fixtureBytes.length, outputPointer,
  fixtureBytes.length - 1) < 0;
const exactCapacityAccepted = api.r03_readback(inputPointer, fixtureBytes.length, outputPointer,
  fixtureBytes.length) === fixtureBytes.length;
requireCheck(shortCapacityRejected && exactCapacityAccepted, 'Readback capacity guard failed');

const frames = fixture.frameProfiles.map(profile => {
  const frame = new Int32Array(3);
  const status = api.r03_frame(profile.clientWidth, profile.clientHeight, profile.scale120,
    profile.portrait ? 1 : 0, profile.present ? 1 : 0, resultPointer);
  requireCheck(status === 0, `GX rejected frame profile ${profile.id}`);
  frame.set(resultWords.subarray(0, 3));
  return {
    id: profile.id,
    input: profile,
    result: { width: frame[0], height: frame[1], surfaceId: frame[2] },
  };
});
for (const frame of frames) {
  requireCheck(frame.result.width === frame.input.clientWidth && frame.result.height === frame.input.clientHeight,
    `GX frame dimensions differ for ${frame.id}`);
  requireCheck(frame.result.surfaceId === 3, `GX synthetic surface id differs for ${frame.id}`);
}

const report = {
  schema: 1,
  integration: 'chromium-nx-lkl-wasm-offline-fixture-check',
  component: {
    version: readCString(bytes, api.r03_version()),
    wasmSHA256: sha256(wasmBytes),
    bytes: wasmBytes.length,
    imports: imports.length,
    memoryBytes: bytes.length,
  },
  fixture: {
    id: fixture.id,
    sha256: sha256(fixtureBytes),
    bytes: fixtureBytes.length,
    board: fixture.scene.board,
    capture: fixture.capture,
    raceNotes: fixture.raceNotes,
  },
  lklCallbackInspection: { ...inspection, exactCopy: true, shortCapacityRejected, exactCapacityAccepted },
  gxFrameResults: frames,
  capability: {
    measured: ['LKL I/O callback byte inspection', 'readback bounds', 'GX logical frame sizing'],
    notClaimed: ['Linux kernel boot', 'guest OS', 'full Chromium browser', 'GPU rendering', 'live stream', 'live game capture'],
  },
};

await mkdir(path.dirname(outputPath), { recursive: true });
const pending = `${outputPath}.pending`;
await writeFile(pending, `${JSON.stringify(report, null, 2)}\n`, { flag: 'w' });
await rename(pending, outputPath).catch(async error => {
  await rm(pending, { force: true });
  throw error;
});
process.stdout.write(`${JSON.stringify({ output: path.relative(path.resolve(here, '../../..'), outputPath), fixture: report.fixture.sha256, wasm: report.component.wasmSHA256, frames: frames.length, checks: 'passed' })}\n`);
