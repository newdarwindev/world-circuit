'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {wilson}=require('./metrics');
test('Wilson interval includes observed rate and handles extremes',()=>{
 assert.deepEqual(wilson(0,0),null);
 const zero=wilson(0,20),all=wilson(20,20),middle=wilson(5,20);
 assert.equal(zero[0],0);assert.ok(zero[1]>.16&&zero[1]<.17);
 assert.ok(all[0]>.83&&all[0]<.84);assert.equal(all[1],1);
 assert.ok(middle[0]<.25&&middle[1]>.25);
});
test('Wilson rejects inconsistent counts',()=>{
 assert.throws(()=>wilson(-1,3),RangeError);assert.throws(()=>wilson(4,3),RangeError);
});
