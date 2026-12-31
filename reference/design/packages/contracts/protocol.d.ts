// New Darwin World Circuit | proposed game-only protocol 1
// Declarations only. No executable game, engine, or third-party assets.
export type Game = 'G01'|'G02'|'G03'|'G04'|'G05'|'G06'|'G07'|'G08'
export type Id = string // [a-z][a-z0-9-]{0,39}
export type UInt = number // integer in the inclusive range 0..4294967295
export type Int = number // integer in the inclusive range -2147483648..2147483647
export type Seat = number // 0..15. Only 0 and 1 can operate gameplay controls
export type XY = { x: Int, y: Int }
export type Data = null|boolean|Int|string|readonly Data[]|{ readonly [key: string]: Data }
export type Pins = {
  v: 1, build: Id, rules: Id, catalog: Id, hz: 60, rng: 'lcg32-v1'
}
export type Start = {
  game: Game, venue: Id, seed: UInt, players: Seat[], voters: Seat[]
}
export type Control =
  | { type: 'axis', control: 'move'|'view', x: Int, y: Int } // -127..127
  | { type: 'press', control: 'primary'|'secondary'|'up'|'down'|'left'|'right' }
  | { type: 'choose', choice: Id }
  | { type: 'vote', poll: Id, option: Id }
export type Route =
  | { type: 'guest', game: 'G04'|'G06' }
  | { type: 'restart' } | { type: 'return' }
export type Action = {
  tick: UInt, seq: UInt, frame: UInt, seat: Seat, body: Control|Route
}
export type Replay = {
  pins: Pins, start: Start, endTick: UInt, actions: Action[]
}
export type Recipe = {
  id: Id, kind: 'toy'|'rule'|'world'|'monster'|'object',
  tiles: Id[], palette: Id, behavior: Id
}
export type Gate = {
  id: Id, center: XY, halfSize: XY, normal: '+x'|'-x'|'+y'|'-y',
  to: Id, anchor: XY, quarterTurns: 0|1|2|3
}
export type Arena = { venue: Id, bounds: XY, gates: Gate[], spawn: XY }
export type Ball = { id: Id, venue: Id, p: XY, velocity: XY }
export type Signal =
  | { type: 'score', seat: Seat, delta: Int }
  | { type: 'pollClosed', poll: Id, winner: Id|null, applyTick: UInt }
  | { type: 'crossed', ball: Ball, from: Id, gate: Id }
  | { type: 'mimicked', step: UInt, assisted: boolean }
  | { type: 'finished', result: 'win'|'loss'|'draw' }
export type SystemEvent =
  | { type: 'opened', caller: UInt, game: Game }
  | { type: 'returned', resume: UInt|null }
  | { type: 'restarted', prior: UInt }
  | { type: 'badge', id: Id }
export type GameEvent = {
  tick: UInt, order: UInt, frame: UInt, body: Signal|SystemEvent
}
export type Frame<S extends Data = Data> = {
  id: UInt, game: Game, venue: Id, localTick: UInt, rngState: UInt, data: S
}
export type State = {
  pins: Pins, start: Start, tick: UInt, nextFrame: UInt,
  stack: Frame[], earned: Id[]
}
export type SceneItem = {
  id: Id, primitive: 'box'|'disc'|'line'|'glyph', p: XY, size: XY, paint: Id
}
export type View = { items: SceneItem[], prompts: Id[], scores: Int[] }
export type SeatInput = { seat: Seat, seq: UInt, body: Control }
export type Init = {
  game: Game, venue: Id, seed: UInt, players: Seat[], voters: Seat[],
  arenas: readonly Arena[], recipes: readonly Recipe[]
}
export type Step<S extends Data> = {
  data: S, rngState: UInt, signals: Signal[]
}
export interface GamePlugin<S extends Data> {
  readonly game: Game
  readonly version: Id
  init(ctx: Readonly<Init>): S
  step(frame: Readonly<Frame<S>>, input: readonly SeatInput[],
       ctx: Readonly<Init>): Step<S>
  view(frame: Readonly<Frame<S>>, observer: Seat): View
}
export type Progress = { v: 1, badges: Id[] }
export type EpisodePort = {
  reset(start: Start): View
  legal(seat: Seat): readonly (Control|Route)[]
  advance(input: readonly Action[]): {
    views: View[], reward: Int[], done: boolean
  }
}

