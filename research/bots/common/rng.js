'use strict';

// The game-only environments use the same unsigned 32-bit LCG as the shared game RNG.
class Lcg32 {
  constructor(seed) { this.state = (seed >>> 0) || 0x9e3779b9; }
  nextUint32() { this.state = (Math.imul(this.state, 1664525) + 1013904223) >>> 0; return this.state; }
  random() { return this.nextUint32() / 4294967296; }
  int(limit) { if (!Number.isInteger(limit) || limit < 1) throw new Error('limit must be positive'); return Math.floor(this.random() * limit); }
}

module.exports = { Lcg32 };
