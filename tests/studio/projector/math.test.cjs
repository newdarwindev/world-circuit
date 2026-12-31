'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const W=require('../../../src/studio/projector.js');

const identity=new Float32Array([1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]);

test('project maps world-space TL/TR/BR/BL into top-left screen coordinates',()=>{
  const q=[[-.5,.5,0],[.5,.5,0],[.5,-.5,0],[-.5,-.5,0]];
  assert.deepEqual(W.project(identity,q,{x:10,y:20,width:200,height:100}),[[60,45],[160,45],[160,95],[60,95]]);
});

test('project uses a column-major perspective matrix with the expected divide',()=>{
  const n=1,f=10,pp=[1,0,0,0,0,1,0,0,0,0,-(f+n)/(f-n),-1,0,0,-2*f*n/(f-n),0];
  const q=[[-1,1,-2],[1,1,-2],[1,-1,-2],[-1,-1,-2]];
  assert.deepEqual(W.project(pp,q,{x:0,y:0,width:100,height:100}),[[25,25],[75,25],[75,75],[25,75]]);
});

test('project preserves partially clipped coordinates and rejects fully clipped or behind-camera quads',()=>{
  const partial=[[-2,.5,0],[.5,.5,0],[.5,-.5,0],[-2,-.5,0]];
  const projected=W.project(identity,partial,{x:0,y:0,width:100,height:100});
  assert.ok(projected);assert.ok(projected[0][0]<0);assert.ok(projected[1][0]>0);
  const left=[[-3,.5,0],[-2,.5,0],[-2,-.5,0],[-3,-.5,0]];
  assert.equal(W.project(identity,left,{x:0,y:0,width:100,height:100}),null);
  const behind=identity.slice();behind[15]=-1;
  assert.equal(W.project(behind,partial,{x:0,y:0,width:100,height:100}),null);
});

test('uv is perspective-correct, ordered TL/TR/BR/BL and preserves flipped orientation',()=>{
  const trapezoid=[[0,0],[100,0],[80,100],[20,100]];
  assert.deepEqual(W.uv(trapezoid,0,0),{x:0,y:0});
  assert.deepEqual(W.uv(trapezoid,100,0),{x:1,y:0});
  assert.deepEqual(W.uv(trapezoid,80,100),{x:1,y:1});
  assert.deepEqual(W.uv(trapezoid,20,100),{x:0,y:1});
  const center=W.uv(trapezoid,50,62.5);assert.ok(Math.abs(center.x-.5)<1e-10&&Math.abs(center.y-.5)<1e-10,center);
  assert.equal(W.uv(trapezoid,120,50),null);
  const flipped=[[100,0],[0,0],[0,100],[100,100]];
  assert.deepEqual(W.uv(flipped,75,25),{x:.25,y:.25});
  assert.equal(W.uv([[0,0],[1,1],[2,2],[3,3]],1,1),null);
});

test('flat fallback draws a bounded tessellated mesh, clips each triangle and restores context state',()=>{
  let saves=0,restores=0,clips=0,draws=0,transforms=0;
  const ctx={save(){saves++},restore(){restores++},beginPath(){},moveTo(){},lineTo(){},closePath(){},clip(){clips++},
    setTransform(){transforms++},drawImage(src){assert.equal(src.width,20);draws++},getTransform(){return {a:1,b:0,c:0,d:1,e:0,f:0}}};
  const n=W.flat(ctx,{width:20,height:20},[[10,10],[110,20],[85,100],[20,90]]);
  assert.equal(n,128);assert.equal(draws,n);assert.equal(clips,n);assert.equal(transforms,n);
  assert.equal(saves,restores);
  assert.equal(W.flat(ctx,{width:0,height:2},[[0,0],[1,0],[1,1],[0,1]]),0);
});
