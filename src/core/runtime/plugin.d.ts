/** One application per sandboxed game document. Only data crosses to the host. */
import type {
  UInt, GameId, ModeId, ModeVersion, Attempt, ReplayRecord, RouteKind, InputAction,
  InputTarget, GameEventBody, Result, JsonValue
} from './types';

export type Launch = Pick<Attempt, 'modeId' | 'modeVersion' | 'route' | 'seed' | 'frame'> & {
  serial: UInt;
  game: GameId;
  reduced: boolean;
  pads?: boolean;
  venue: string;
  challenge: boolean;
  tour?: string;
  trail?: boolean;
  block?: 'spring'|'blink'|'turn'|'sponge'|null;
  speed: 1 | 2 | 4;
};
export type View = Readonly<{
  tick: UInt;
  frame: UInt;
  game: ModeId;
  seed: UInt;
  phase: 'live' | 'paused' | 'complete';
  changes: UInt;
  limit: string | null;
  replay: boolean;
}>;
/** The driver's closure retains the game state, input queue and clock. */
export interface GamePlugin {
  readonly game: ModeId;
  readonly version: ModeVersion;
  init(): void;
  step(): void;
  view(): View;
}
export interface InputPort {
  play(action: InputAction): void;
  flush(): void;
  release(): void;
  pad(command: {seat: 0 | 1; code: string; down: boolean}): void;
}
export type WireResult = Pick<Result, 'outcome' | 'score'> & { assisted: boolean };
export interface VisitBridge {
  readonly runId: string | null;
  begin(options?: {variant: 'circuit'}): void;
  abandon(): void;
  matchStats?(value: { rally: UInt; bankShot: boolean }): void;
  finish(result: WireResult): void;
}
export interface GameAPI {
  readonly tick: UInt;
  readonly seed: UInt;
  readonly route: RouteKind;
  readonly venue: string;
  readonly challenge: boolean;
  readonly actingSeat: 0 | 1;
  readonly replay: boolean;
  readonly paused: boolean;
  now(): number;
  view(): View;
  random(): number;
  fill<T extends Uint32Array>(words: T): T;
  raf(callback: (simulationMilliseconds: number) => void): UInt;
  record(action: InputAction['action'], target?: InputTarget, seat?: 0 | 1): void;
  event(body: GameEventBody): void;
  observe(read: () => JsonValue | Record<string, unknown>): void;
  choices(play: (choice: string) => void): void;
  scene(view: {width: UInt; height: UInt; split: boolean; reduced: boolean}): JsonValue | null;
  input(port: InputPort): void;
  capture(element: Element, pointerId: number): void;
  hasCapture(element: Element, pointerId: number): boolean;
  focus(element: HTMLElement, options?: FocusOptions): void;
  onVisibility(callback: () => void): void;
  onBlur(callback: () => void): void;
  invalidate(reason: string): void;
  send(message: Record<string, unknown>, origin?: '*'): void;
}
export interface GameConfig extends Launch {
  bindings?: Record<string,string>;
  standalone?: boolean;
  playback?: { inputs: ReplayRecord['inputs']; ordinal: UInt; endTick: UInt };
}
declare global {
  const WCGame: Readonly<GameAPI>;
  const WCConfig: Readonly<GameConfig>;
  interface Window { readonly WCGame: Readonly<GameAPI>; readonly WCBridge?: Readonly<VisitBridge>; }
}
