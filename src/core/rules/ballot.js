/* Pure local ballot rules; the same frozen API is exposed in Node and browsers. */
((root, factory) => {
  'use strict';
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) Object.defineProperty(root, 'WCBallot', { value: Object.freeze(api), configurable: true });
})(typeof globalThis === 'object' ? globalThis : this, () => {
  'use strict';
  const MAX_TICK = 0xffffffff;
  const ID = /^[a-z][a-z0-9-]{0,39}$/;
  const isTick = n => Number.isSafeInteger(n) && n >= 0 && n <= MAX_TICK;
  const isSeat = n => Number.isInteger(n) && n >= 0 && n <= 15;
  const dense = a => Array.isArray(a) && Object.keys(a).length === a.length &&
    Array.from({length:a.length},(_,i)=>Object.prototype.hasOwnProperty.call(a,i)).every(Boolean);
  const isRecord = x => x !== null && typeof x === 'object' && !Array.isArray(x) &&
    (Object.getPrototypeOf(x) === Object.prototype || Object.getPrototypeOf(x) === null);
  const fields = ['id','options','seats','tick','rotation','fallback','order','closesAt','votes'];
  function freezePoll(poll) {
    for (const vote of poll.votes) Object.freeze(vote);
    Object.freeze(poll.votes); Object.freeze(poll.options); Object.freeze(poll.seats); Object.freeze(poll.order);
    return Object.freeze(poll);
  }
  function isPoll(p) {
    if (!isRecord(p) || Object.keys(p).sort().join('|') !== fields.slice().sort().join('|')) return false;
    if (typeof p.id !== 'string' || !ID.test(p.id) || !dense(p.options) || p.options.length < 2 || p.options.length > 8 ||
        p.options.some(x => typeof x !== 'string' || !ID.test(x)) || new Set(p.options).size !== p.options.length) return false;
    if (!dense(p.seats) || p.seats.length > 16 || p.seats.some(x => !isSeat(x)) ||
        new Set(p.seats).size !== p.seats.length || p.seats.some((x,i) => i > 0 && p.seats[i-1] >= x)) return false;
    if (!isTick(p.tick) || !isTick(p.closesAt) || p.closesAt !== p.tick + 480 ||
        !Number.isSafeInteger(p.rotation) || p.rotation < 0 ||
        !(p.fallback === null || (typeof p.fallback === 'string' && ID.test(p.fallback)))) return false;
    if (!dense(p.order) || p.order.length !== p.options.length || new Set(p.order).size !== p.options.length ||
        p.order.some((x,i) => x !== p.options[(p.rotation % p.options.length + i) % p.options.length])) return false;
    if (!dense(p.votes) || p.votes.length > p.seats.length) return false;
    const voted = new Set();
    return p.votes.every((v,i) => isRecord(v) && Object.keys(v).sort().join('|') === 'option|seat|tick' &&
      p.seats.includes(v.seat) && !voted.has(v.seat) && (voted.add(v.seat), p.options.includes(v.option)) &&
      isTick(v.tick) && v.tick >= p.tick && v.tick < p.closesAt && (i===0||p.votes[i-1].seat<v.seat));
  }
  function open(input) {
    if (!isRecord(input) || Object.keys(input).sort().join('|') !== 'fallback|id|options|rotation|seats|tick')
      throw new TypeError('invalid ballot open record');
    const {id, options, seats, tick, rotation, fallback} = input;
    if (typeof id !== 'string' || !ID.test(id) || !dense(options) || options.length < 2 || options.length > 8 ||
        options.some(x => typeof x !== 'string' || !ID.test(x)) || new Set(options).size !== options.length)
      throw new TypeError('ballot requires 2..8 unique option IDs');
    if (!dense(seats) || seats.length > 16 || seats.some(x => !isSeat(x)) || new Set(seats).size !== seats.length)
      throw new TypeError('ballot seats must be unique integers in 0..15');
    if (!isTick(tick) || tick > MAX_TICK - 480) throw new TypeError('ballot tick is out of range');
    if (!Number.isSafeInteger(rotation) || rotation < 0) throw new TypeError('rotation must be a nonnegative safe integer');
    if (!(fallback === null || (typeof fallback === 'string' && ID.test(fallback)))) throw new TypeError('invalid fallback ID');
    const offset = rotation % options.length;
    return freezePoll({id,options:options.slice(),seats:seats.slice().sort((a,b)=>a-b),tick,rotation,
      fallback,order:options.slice(offset).concat(options.slice(0,offset)),closesAt:tick+480,votes:[]});
  }
  function cast(poll, seat, option, tick) {
    if (!isPoll(poll) || !isSeat(seat) || !poll.seats.includes(seat) || !poll.options.includes(option) ||
        !isTick(tick) || tick < poll.tick || tick >= poll.closesAt) return poll;
    const votes=poll.votes.filter(v=>v.seat!==seat);
    votes.push({seat,option,tick}); votes.sort((a,b)=>a.seat-b.seat);
    return freezePoll({...poll,votes});
  }
  function close(poll, tick) {
    if (!isPoll(poll) || !isTick(tick) || tick < poll.closesAt) return null;
    const counts={}; for (const option of poll.options) counts[option]=0;
    for (const vote of poll.votes) counts[vote.option]++;
    const total=poll.votes.length;
    let winner=poll.fallback;
    if (total > 0) {
      const high=Math.max(...Object.values(counts));
      winner=poll.order.find(option=>counts[option]===high) ?? null;
    }
    return Object.freeze({winner,counts:Object.freeze(counts),total,order:poll.order,closedAt:tick});
  }
  return {open,cast,close};
});
