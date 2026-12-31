/** World Circuit runtime records. Version 1 is deliberately JSON-only. */
export type UInt = number; // safe integer 0..4294967295
export type Int32 = number; // safe integer -2147483648..2147483647
export type Id = string; // [a-z][a-z0-9-]{0,39}
export type HexDigest = string; // 64 lowercase hexadecimal characters
export type ModeId = 'portal-arcade' | 'zoo-shift' | 'game-mutation' | 'camera-tag' |
  'world-anarchy' | 'windowball' | 'perspective-break' | 'director-cut';
export type ModeVersion = 'v1';
export type GameId = 'G01' | 'G02' | 'G03' | 'G04' | 'G05' | 'G06' | 'G07' | 'G08';
export type Outcome = 'win' | 'loss' | 'draw';
export type Assist = 'standard' | 'assisted' | 'scripted';
export type RouteKind = 'standalone' | 'portal-guest' | 'side-rally' | 'practice';

/** New durable IDs; legacy RC1 IDs remain valid only in the bridge adapters. */
export type EntryId = `e-${string}-${number}`;
export type RunId = `r-${string}-${number}`;
export type ResultId = `result-${RunId}`;

export type Attempt = {
  v: 1;
  modeId: ModeId;
  modeVersion: ModeVersion;
  entryId: EntryId;
  runId: RunId;
  resultId: ResultId;
  route: RouteKind;
  seed: UInt;
  attempt: UInt;
  frame: UInt;
  tick: UInt;
};

export type Result = Pick<Attempt, 'modeId' | 'modeVersion' | 'entryId' | 'runId' | 'resultId'> & {
  v: 1;
  outcome: Outcome;
  reason: Id;
  score: [Int32, Int32];
  assist: Assist;
  qualifying: boolean;
  tick: UInt;
  summary?: { rally: UInt; bankShot: boolean };
};

export type SavePatch = {
  v: 1;
  profileId: Id;
  baseRevision: UInt;
  revision: UInt;
  result: Result;
  addBadges: ModeId[];
  addCosmetics: Id[];
  tourSlot: ModeId | null;
};

export type InputTarget =
  | { kind: 'selector'; selector: string }
  | { kind: 'path'; path: UInt[] };
export type InputAction = {
  tick: UInt;
  seq: UInt;
  frame: UInt;
  seat: 0 | 1;
  target?: InputTarget;
  action:
    | { type: 'axis'; control: 'move' | 'view'; x: Int32; y: Int32 }
    | { type: 'press'; control: 'primary' | 'secondary' | 'up' | 'down' | 'left' | 'right' }
    | { type: 'choose'; choice: Id }
    | { type: 'vote'; poll: Id; option: Id }
    | { type: 'guest'; game: 'G04' | 'G06' }
    | { type: 'restart' | 'return' }
    | { type: 'click' }
    | { type: 'check'; checked: boolean }
    | { type: 'select'; value: string }
    | { type: 'range'; value: Int32 }
    | { type: 'menu'; value: Id | Int32 }
    | { type: 'keydown' | 'keyup'; code: string; key: string }
    | { type: 'move' | 'down' | 'up' | 'pointerclick'; pointerId: UInt; button: 0 | 1 | 2 | 3 | 4;
        buttons: UInt; x: UInt; y: UInt };
};

export type GameEventBody =
  | { type: 'opened'; caller: UInt; game: GameId }
  | { type: 'returned'; resume: UInt | null }
  | { type: 'restarted'; prior: UInt }
  | { type: 'abandoned'; reason: Id }
  | { type: 'score'; seat: 0 | 1; delta: Int32 }
  | { type: 'pollClosed'; poll: Id; winner: Id | null; applyTick: UInt }
  | { type: 'decision'; seat: 0|1; choice: Id }
  | { type: 'recipe'; toy: 0|1|2|3; block: 'spring'|'blink'|'turn'|'sponge'; cells: UInt[] }
  | { type: 'contribution'; seat: 0|1; delta: Int32 }
  | { type: 'crossed'; ballId: Id; from: Id; gate: Id }
  | { type: 'mimicked'; step: UInt; assisted: boolean }
  | { type: 'finished'; resultId: ResultId; outcome: Outcome }
  | { type: 'badge'; id: Id };
export type GameEvent = { tick: UInt; order: UInt; frame: UInt; body: GameEventBody };

export type ReplayPins = {
  v: 1;
  build: Id;
  rulesDigest: HexDigest;
  modeId: ModeId;
  modeVersion: ModeVersion;
  hz: 60;
  rng: 'lcg32-v1';
};
export type ReplayCheckpoint = {
  tick: UInt;
  frame: UInt;
  state: JsonValue;
  eventOffset: UInt;
  stateChecksum: HexDigest;
  eventChecksum: HexDigest;
};
export type ReplayRecord = {
  v: 1;
  pins: ReplayPins;
  attempt: Attempt;
  setup: JsonValue;
  inputs: InputAction[];
  events: GameEvent[];
  results: Result[];
  checkpoints: ReplayCheckpoint[];
  endTick: UInt;
  checksum: HexDigest;
};
/** Replay setup/checkpoint strings are compact tokens; canonical input strings remain bounded. */
export type JsonValue = null | boolean | number | string | JsonValue[] | { [key: string]: JsonValue };

export type ValidationIssue = { path: string; code: string; message: string };
export type ValidationResult<T> = { ok: true; value: T } | { ok: false; errors: ValidationIssue[] };
export type LegacyBridgeRecord =
  | { kind: 'attempt'; modeId: ModeId; modeVersion: 'v1'; visit: UInt; attempt: UInt;
      action: 'begin' | 'abandon' | 'finish'; variant?: 'circuit'; result?: { outcome: Outcome; score: [Int32, Int32]; assisted: boolean };
      summary?: { rally: UInt; bankShot: boolean } }
  | { kind: 'camera-finish'; result: Result };
export interface WCFormatAPI {
  validateAttempt(value: unknown): ValidationResult<Attempt>;
  validateResult(value: unknown): ValidationResult<Result>;
  validateSavePatch(value: unknown): ValidationResult<SavePatch>;
  validateInputAction(value: unknown): ValidationResult<InputAction>;
  validateGameEvent(value: unknown): ValidationResult<GameEvent>;
  validateReplayRecord(value: unknown): ValidationResult<ReplayRecord>;
  validateLegacyBridge(value: unknown): ValidationResult<LegacyBridgeRecord>;
  assertAttempt(value: unknown): asserts value is Attempt;
  assertResult(value: unknown): asserts value is Result;
  assertSavePatch(value: unknown): asserts value is SavePatch;
  assertInputAction(value: unknown): asserts value is InputAction;
  assertGameEvent(value: unknown): asserts value is GameEvent;
  assertReplayRecord(value: unknown): asserts value is ReplayRecord;
  canonicalJSON(value: JsonValue): string;
  checksum(value: JsonValue): HexDigest;
  normalizeLegacyResult(value: unknown, context?: { route?: RouteKind; tick?: UInt }): Result | null;
  normalizeLegacyBridge(value: unknown, context?: { route?: RouteKind; tick?: UInt }): LegacyBridgeRecord | null;
}
declare global { const WCFormat: Readonly<WCFormatAPI>; }
