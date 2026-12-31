/** ND-WC01 joint source freeze wc-prep-r1. No game implementation. */
export * from './protocol'
import type {
  Game, Id, UInt, Int, Seat, Data, Action, GameEvent, GamePlugin, Frame, Replay, View, State
} from './protocol'

export type ModeIds = {
  G01: 'portal-arcade', G02: 'zoo-shift', G03: 'game-mutation', G04: 'camera-tag',
  G05: 'world-anarchy', G06: 'windowball', G07: 'perspective-break', G08: 'director-cut'
}
export type ModeId = ModeIds[Game]
export type ModeVersion = 'v1'
export type Registry = { readonly [G in Game]: {
  readonly modeId: ModeIds[G], readonly version: ModeVersion, readonly game: G,
  readonly plugin: GamePlugin<Data> & {readonly game: G, readonly version: ModeVersion}
}}
export type EntryId = Id
export type RunId = Id
export type ResultId = Id
export type RouteKind = 'standalone' | 'portal-guest' | 'side-rally' | 'practice'
export type Assist = 'standard' | 'assisted' | 'scripted'
export type InputAction = Action
export type VoteIntent = Extract<Action['body'], {type:'vote'}>
export type Venue = 'canopy'|'desk'|'mirror'|'lantern'|'cinder'|'aperture'|'fold'|'echo'
export type Attempt = {
  modeId: ModeId, modeVersion: ModeVersion, entryId: EntryId, runId: RunId,
  route: RouteKind, venue: Venue, seed: UInt, attempt: UInt, frame: UInt
}
export type Parent = { frame: UInt, origin: Id, token: Id, frozen: Frame, permitted: Id }
export type Result = Pick<Attempt, 'modeId'|'modeVersion'|'entryId'|'runId'> & {
  resultId: ResultId, outcome: 'win'|'loss'|'draw', reason: Id, score: Int[],
  assist: Assist, qualifying: boolean, tick: UInt
}
export type SavePatch = {
  v: 1, profileId: Id, baseRevision: UInt, revision: UInt, result: Result,
  addBadges: Id[], addCosmetics: Id[], tourSlot: ModeId|null
}
export type JournalEvent = {
  runId: RunId, entryId: EntryId, revision: UInt, event: GameEvent
}
export type Transfer = {
  transferId: Id, runId: RunId, tick: UInt, ballId: Id, from: Venue, to: Venue,
  edgeQ16: UInt, positionThousandths: [UInt, UInt], possessor: Seat|null, velocity: [Int, Int], lastTouch: Seat|null, score: [UInt,UInt],
  quarterTurns: 0|1|2|3, cancelled: boolean
}
export type Checkpoint = {
  tick: UInt, revision: UInt, eventOffset: UInt, state: State, active: Attempt|null,
  parent: Parent|null, consumedTokens: Id[], committed: Result[], context: Data
}
export type ReplayRecord = {
  v: 1, saveVersion: 1, replay: Replay, modeVersions: Record<ModeId,ModeVersion>,
  entry: Attempt, roles: Id[], inputMap: Id, assists: Assist[], initial: Checkpoint,
  journal: JournalEvent[], checkpoints: Checkpoint[], results: Result[]
}
export type AssetRef = {
  id: Id, revision: UInt, author: Id, source: string, rights: string,
  approval: 'hold'|'approved', sha256: string|null,
  fallback: 'core-box'|'core-disc'|'core-line'|'core-glyph'
}
export type SceneFrame = {
  game: Game, modeVersion: ModeVersion, frameId: UInt, localTick: UInt, observer: Seat,
  viewIndex: UInt, view: View, extension: Data|null
}
