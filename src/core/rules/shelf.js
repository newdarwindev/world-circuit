/* Durable local receipts for completed three-stop tours. */
((root, factory) => {
  'use strict';
  const tour = root?.WCTour || (typeof require === 'function' ? require('./tour.js') : null);
  const api = factory(tour);
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) Object.defineProperty(root, 'WCTourShelf', { value: Object.freeze(api), configurable: true });
})(typeof globalThis === 'object' ? globalThis : this, Tour => {
  'use strict';
  if (!Tour || typeof Tour.save !== 'function' || typeof Tour.restore !== 'function') throw new Error('WCTour is required');

  const PREFIX = 'ndwc.c1.tour.v1.';
  const DURABLE_EPOCH = /^(?:legacy-v1|[0-9a-f]{32})$/;
  const SESSION_EPOCH = /^session-[0-9a-f]{32}$/;
  const MAX_RECEIPTS = 4;
  const MAX_RECEIPT_CHARS = 1500000;
  const clone = value => JSON.parse(JSON.stringify(value));
  const json = value => JSON.stringify(value);
  const plain = value => value !== null && typeof value === 'object' && !Array.isArray(value) &&
    (Object.getPrototypeOf(value) === Object.prototype || Object.getPrototypeOf(value) === null);
  const validEpoch = epoch => typeof epoch === 'string' && (DURABLE_EPOCH.test(epoch) || SESSION_EPOCH.test(epoch));
  const keyFor = (epoch, id) => PREFIX + epoch + '.' + id;
  const same = (a, b) => json(a) === json(b);

  function validateComplete(state, journal) {
    let saved;
    try { saved = Tour.save(state); } catch { return null; }
    if (saved.phase !== 'complete' || saved.trailAwarded !== true || saved.points !== 3 || saved.stamps.length !== 3 ||
        !Array.isArray(journal) || journal.length > 8192 || Object.keys(journal).length !== journal.length) return null;

    const attempted = new Set(saved.attempts.map(row => row.attempt.resultId));
    // Legacy placeholders are harmless when unrelated to this tour. The reducer also
    // accepts placeholders, but they can never satisfy the durable-match check below.
    const relevant = journal.filter(row => plain(row) && typeof row.resultId === 'string' && attempted.has(row.resultId));
    let restored;
    try { restored = Tour.restore(saved, relevant); } catch { return null; }
    if (!restored || restored.phase !== 'complete' || restored.trailAwarded !== true || restored.points !== 3 || restored.stamps.length !== 3) return null;

    const matches = new Map();
    for (const row of relevant) {
      if (matches.has(row.resultId)) return null;
      matches.set(row.resultId, row);
    }
    const history = saved.history.filter(row => row.tourPoints === 1);
    if (history.length !== 3) return null;
    const resultIds = new Set(), modeIds = new Set();
    let completedAt = 0;
    for (const terminal of history) {
      if (!terminal || terminal.source === 'journal' && terminal.tick !== null || terminal.source !== 'terminal' && terminal.source !== 'journal' ||
          terminal.outcome !== 'win' || terminal.assist !== 'standard' || terminal.qualifying !== true || terminal.tourPoints !== 1 ||
          resultIds.has(terminal.resultId) || modeIds.has(terminal.modeId)) return null;
      const attemptRef = saved.attempts.find(ref => ref.attempt.resultId === terminal.resultId && ref.attempt.runId === terminal.runId);
      const row = matches.get(terminal.resultId);
      if (!attemptRef || attemptRef.selectionNo !== terminal.selectionNo || attemptRef.attempt.modeId !== terminal.modeId ||
          attemptRef.attempt.route !== 'standalone' || !plain(row) ||
          Object.keys(row).sort().join('|') !== 'assisted|completedAt|modeId|outcome|resultId|route|score' ||
          row.route !== 'standalone' || row.modeId !== terminal.modeId || row.outcome !== terminal.outcome || row.assisted !== false ||
          !Array.isArray(row.score) || !same(row.score, terminal.score) || !Number.isSafeInteger(row.completedAt) || row.completedAt < 0) return null;
      resultIds.add(terminal.resultId);
      modeIds.add(terminal.modeId);
      completedAt = Math.max(completedAt, row.completedAt);
    }
    if (resultIds.size !== 3 || modeIds.size !== 3) return null;
    const restoredIds = new Set(restored.stamps.map(stamp => stamp.resultId));
    if (restoredIds.size !== 3 || [...resultIds].some(id => !restoredIds.has(id))) return null;
    return { state: saved, completedAt };
  }

  function open(store) {
    let currentEpoch = null;
    let memory = new Map();
    let durableIds = new Set();
    let storageUsable = !!store && typeof store.getItem === 'function' && typeof store.setItem === 'function' &&
      typeof store.removeItem === 'function' && typeof store.key === 'function';

    function prefix(epoch) { return PREFIX + epoch + '.'; }
    function ordered(rows) {
      return [...rows.values()].sort((a,b) => b.completedAt-a.completedAt || (a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
    }
    function recordFrom(raw, epoch, journal) {
      let row;
      try { row = JSON.parse(raw); } catch { return null; }
      if (!plain(row) || Object.keys(row).sort().join('|') !== 'completedAt|epoch|id|state|v' || row.v !== 1 ||
          row.epoch !== epoch || typeof row.id !== 'string' || !/^[a-z][a-z0-9-]{0,39}$/.test(row.id) ||
          !Number.isSafeInteger(row.completedAt) || row.completedAt < 0) return null;
      const checked = validateComplete(row.state, journal);
      if (!checked || checked.state.id !== row.id || checked.completedAt !== row.completedAt) return null;
      return { id: row.id, completedAt: row.completedAt, state: checked.state };
    }
    function readStored(epoch, journal) {
      const rows = new Map();
      if (!storageUsable || SESSION_EPOCH.test(epoch)) return rows;
      try {
        if (!Number.isInteger(store.length)) throw new Error('storage enumeration unavailable');
        const start = prefix(epoch);
        for (let i=0; i<store.length; i++) {
          const key = store.key(i);
          if (typeof key !== 'string' || !key.startsWith(start)) continue;
          const raw = store.getItem(key);
          if (raw === null || raw.length > MAX_RECEIPT_CHARS) continue;
          const row = recordFrom(raw, epoch, journal);
          if (row && key === keyFor(epoch,row.id)) rows.set(row.id,row);
        }
      } catch { storageUsable = false; rows.clear(); }
      return rows;
    }
    function trimStored(epoch, keepIds) {
      if (!storageUsable || SESSION_EPOCH.test(epoch)) return;
      try {
        const start = prefix(epoch), remove = [];
        for (let i=0; i<store.length; i++) {
          const key = store.key(i);
          if (typeof key === 'string' && key.startsWith(start)) {
            const id = key.slice(start.length);
            if (!keepIds.has(id)) remove.push(key);
          }
        }
        for (const key of remove) store.removeItem(key);
      } catch { storageUsable = false; }
    }
    function snapshot() {
      const rows = ordered(memory).slice(0,MAX_RECEIPTS);
      const persistence = rows.length === 0 ? 'none' : rows.some(row => !durableIds.has(row.id)) ? 'session-only' : 'local';
      return clone({ earned: rows.length > 0, persistence, receipts: rows.map(row => ({id:row.id,completedAt:row.completedAt,state:row.state})) });
    }
    function refresh(epoch, journal) {
      if (!validEpoch(epoch) || !Array.isArray(journal) || journal.length > 8192 || Object.keys(journal).length !== journal.length) {
        currentEpoch = null; memory = new Map(); durableIds = new Set(); return snapshot();
      }
      if (epoch !== currentEpoch) { currentEpoch = epoch; memory = new Map(); durableIds = new Set(); }
      const local = readStored(epoch,journal);
      const next = new Map(local);
      for (const [id,row] of memory) {
        if (next.has(id)) continue;
        const checked = validateComplete(row.state,journal);
        if (checked && checked.state.id === id && checked.completedAt === row.completedAt) next.set(id,row);
      }
      memory = next;
      durableIds = new Set(local.keys());
      if (!SESSION_EPOCH.test(epoch)) {
        const keep = new Set(ordered(memory).slice(0,MAX_RECEIPTS).map(item=>item.id));
        trimStored(epoch,keep);
        memory = new Map(ordered(memory).filter(item=>keep.has(item.id)).map(item=>[item.id,item]));
        durableIds = new Set([...durableIds].filter(id=>keep.has(id)));
      }
      return snapshot();
    }
    function commit(epoch, journal, state) {
      if (!validEpoch(epoch) || currentEpoch !== null && epoch !== currentEpoch || !Array.isArray(journal)) return snapshot();
      if (currentEpoch === null) currentEpoch = epoch;
      refresh(epoch,journal);
      const checked = validateComplete(state,journal);
      if (!checked) return snapshot();
      const row = {id:checked.state.id,completedAt:checked.completedAt,state:checked.state};
      const existing = memory.get(row.id);
      if (existing) return same(existing.state,row.state) ? snapshot() : snapshot();
      const serialized = json({v:1,epoch,id:row.id,completedAt:row.completedAt,state:row.state});
      if (serialized.length > MAX_RECEIPT_CHARS) return snapshot();

      if (storageUsable && !SESSION_EPOCH.test(epoch)) {
        const key = keyFor(epoch,row.id);
        try {
          const prior = store.getItem(key);
          if (prior !== null) {
            const priorRow = recordFrom(prior,epoch,journal);
            if (!priorRow || !same(priorRow.state,row.state)) return snapshot();
            memory.set(row.id,priorRow); durableIds.add(row.id);
          } else {
            store.setItem(key,serialized);
            if (store.getItem(key) !== serialized) throw new Error('shelf write did not persist');
            memory.set(row.id,row); durableIds.add(row.id);
          }
          // Re-read after the write: another tab may have committed a distinct tour
          // between our initial refresh and this receipt, and must not be pruned.
          refresh(epoch,journal);
        } catch {
          storageUsable = false;
          memory.set(row.id,row);
        }
      } else {
        memory.set(row.id,row);
        const keep = new Set(ordered(memory).slice(0,MAX_RECEIPTS).map(item=>item.id));
        memory = new Map(ordered(memory).filter(item=>keep.has(item.id)).map(item=>[item.id,item]));
      }
      return snapshot();
    }
    function retire(oldEpoch) {
      if (!validEpoch(oldEpoch)) return snapshot();
      if (oldEpoch === currentEpoch) { currentEpoch = null; memory = new Map(); durableIds = new Set(); }
      if (storageUsable && !SESSION_EPOCH.test(oldEpoch)) {
        try {
          const start = prefix(oldEpoch), keys = [];
          for (let i=0; i<store.length; i++) { const key=store.key(i); if (typeof key==='string' && key.startsWith(start)) keys.push(key); }
          for (const key of keys) store.removeItem(key);
        } catch { storageUsable = false; }
      }
      return snapshot();
    }
    return Object.freeze({refresh,commit,snapshot,retire});
  }
  return Object.freeze({open});
});
