'use strict';
const assert = require('node:assert/strict');
const ballot = require('../../src/core/rules/ballot.js');

const opened = ballot.open({
  id: 'game-mutation-r1-table',
  options: ['p01', 'p02'],
  seats: [1, 0],
  tick: 120,
  rotation: 1,
  fallback: 'p02',
});
assert.deepEqual(opened.seats, [0, 1]);
assert.deepEqual(opened.order, ['p02', 'p01']);
assert.equal(opened.closesAt, 600);
assert.ok(Object.isFrozen(opened));
assert.ok(Object.isFrozen(opened.options));
assert.ok(Object.isFrozen(opened.seats));
assert.ok(Object.isFrozen(opened.order));

let poll = ballot.cast(opened, 0, 'p01', 121);
assert.equal(poll.votes.length, 1);
assert.equal(ballot.close(poll, 599), null);
assert.equal(ballot.close(poll, 600).total, 1); // frozen seats can pass; only actual casts count

const seat1 = ballot.cast(poll, 1, 'p02', 200);
poll = ballot.cast(seat1, 0, 'p02', 201); // recast replaces seat 0; it does not add another vote
assert.equal(poll.votes.length, 2);
assert.deepEqual(poll.votes.map(v => v.seat), [0, 1]);
const tied = ballot.cast(poll, 0, 'p01', 202); // one choice per seat is represented in the tally
const tieResult = ballot.close(tied, 600);
assert.equal(tieResult.total, 2);
assert.equal(tieResult.winner, 'p02'); // 1–1 tie follows the visible rotated order
assert.deepEqual(tieResult.order, ['p02', 'p01']);
assert.equal(tieResult.closedAt, 600);
assert.ok(Object.isFrozen(tieResult));
assert.ok(Object.isFrozen(tieResult.counts));

const noVotes = ballot.open({
  id: 'game-mutation-r2-table',
  options: ['p03', 'p04'],
  seats: [0, 1],
  tick: 1000,
  rotation: 0,
  fallback: 'p03',
});
const fallback = ballot.close(noVotes, noVotes.closesAt);
assert.equal(fallback.winner, 'p03');
assert.equal(fallback.total, 0);

assert.equal(ballot.cast(opened, 2, 'p01', 121), opened); // seat was not frozen into this poll
assert.equal(ballot.cast(opened, 0, 'unknown', 121), opened); // ineligible option
assert.equal(ballot.cast(opened, 0, 'p01', opened.closesAt), opened); // closed window
assert.throws(() => ballot.open({id: 'bad', options: ['P01', 'p02'], seats: [0, 1], tick: 0, rotation: 0, fallback: 'p01'}));
console.log('WCBallot CPU checks passed');
