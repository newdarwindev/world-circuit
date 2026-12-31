type BallotId = string; // [a-z][a-z0-9-]{0,39}
type BallotSeat = number; // integer 0..15
type BallotVote = { readonly seat: BallotSeat; readonly option: BallotId; readonly tick: number };
type BallotPoll = {
  readonly id: BallotId;
  readonly options: readonly BallotId[];
  readonly seats: readonly BallotSeat[];
  readonly tick: number;
  readonly rotation: number;
  readonly fallback: BallotId | null;
  readonly order: readonly BallotId[];
  readonly closesAt: number;
  readonly votes: readonly BallotVote[];
};
type BallotOpen = {
  id: BallotId;
  options: readonly BallotId[];
  seats: readonly BallotSeat[];
  tick: number;
  rotation: number;
  fallback: BallotId | null;
};
type BallotClose = {
  readonly winner: BallotId | null;
  readonly counts: Readonly<Record<BallotId, number>>;
  readonly total: number;
  readonly order: readonly BallotId[];
  readonly closedAt: number;
};
interface WCBallotAPI {
  open(input: BallotOpen): BallotPoll;
  cast(poll: BallotPoll, seat: BallotSeat, option: BallotId, tick: number): BallotPoll;
  close(poll: BallotPoll, tick: number): BallotClose | null;
}
declare const WCBallot: Readonly<WCBallotAPI>;
export = WCBallot;
declare global {
  interface Window { WCBallot: Readonly<WCBallotAPI> }
}
