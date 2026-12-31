/* Shared geometry pass. One mesh per shape, one 64-byte transform and tint
   per instance. The portable path emits the same transformed triangles. */
(function(root){
  'use strict';
  const vertex=`
attribute vec3 aPosition, aNormal;
attribute vec4 aColor;
uniform mat4 uVP;
varying vec3 vN;
varying vec4 vColor;
#ifdef INSTANCED
attribute vec3 aX,aY,aZ,aOrigin;
vec3 dual(vec3 v){return v/max(dot(v,v),.00000001);}
#endif
void main(){
  vColor=aColor;
#ifdef INSTANCED
  vN=mat3(dual(aX),dual(aY),dual(aZ))*aNormal;
  vec3 pos=mat3(aX,aY,aZ)*aPosition+aOrigin;
#else
  vN=aNormal;
  vec3 pos=aPosition;
#endif
  gl_Position=uVP*vec4(pos,1.);
}`;
  const frag=`
precision mediump float;
varying vec3 vN;
varying vec4 vColor;
void main(){
  vec3 n=normalize(vN);
  float key=dot(n,normalize(vec3(-.50,.78,.62)));
  float sky=.5+.5*n.y;
  float fill=max(0.,dot(n,normalize(vec3(.65,.32,.42))));
  float edge=pow(1.-abs(n.z),3.);
  float sheen=pow(max(0.,dot(n,normalize(vec3(-.38,.65,.83)))),22.);
  vec3 light=mix(vec3(.54,.53,.64),vec3(.75,.82,.88),sky);
  light+=vec3(1.,.90,.79)*smoothstep(-.14,.86,key)*.47;
  light+=vec3(.82,.9,1.)*fill*.22;
  vec3 rim=mix(vec3(.13,.21,.32),vec3(1.,.65,.29),sky);
  gl_FragColor=vec4(vColor.rgb*light+rim*edge*.23+vec3(1.,.91,.76)*sheen*.092,vColor.a);
}`;
  function create(gl,portable=false){
    let instances=portable?null:gl.getExtension('ANGLE_instanced_arrays');
    const program=gl.createProgram();
    for(const [type,src] of [[gl.VERTEX_SHADER,(instances?'#define INSTANCED\n':'')+vertex],[gl.FRAGMENT_SHADER,frag]]){
      const s=gl.createShader(type);
      gl.shaderSource(s,src);gl.compileShader(s);
      const ok=gl.getShaderParameter(s,gl.COMPILE_STATUS);
      if(!ok){const message=gl.getShaderInfoLog(s);gl.deleteShader(s);gl.deleteProgram(program);throw Error(message)}
      gl.attachShader(program,s);gl.deleteShader(s);
    }
    gl.linkProgram(program);
    if(!gl.getProgramParameter(program,gl.LINK_STATUS)){
      const msg=gl.getProgramInfoLog(program);gl.deleteProgram(program);throw Error(msg);
    }
    const buffer=gl.createBuffer(),vp=gl.getUniformLocation(program,'uVP');
    const attr=name=>gl.getAttribLocation(program,'a'+name);
    const pos=attr('Position'),normal=attr('Normal'),tint=attr('Color');
    const matrix=['X','Y','Z','Origin'].map(attr);
    let data=new Float32Array(0),allocated=0,submitted=0,peak=0;
    const point=(key,size,stride,offset)=>{
      gl.enableVertexAttribArray(key);gl.vertexAttribPointer(key,size,gl.FLOAT,false,stride,offset);
    };
    function reserve(count){
      if(count>data.length)data=new Float32Array(2**Math.ceil(Math.log2(Math.max(count,128))));
    }
    function upload(used){
      gl.bindBuffer(gl.ARRAY_BUFFER,buffer);
      if(allocated<data.byteLength){
        allocated=data.byteLength;
        gl.bufferData(gl.ARRAY_BUFFER,allocated,gl.DYNAMIC_DRAW);
      }
      gl.bufferSubData(gl.ARRAY_BUFFER,0,data.subarray(0,used));
      submitted+=used*4;
    }
    function emit(group){
      const g=group[0].g;
      reserve(group.length*16);
      let t=0;
      for(const {m,c} of group){
        for(let j=0;j<16;j+=4){data[t++]=m[j];data[t++]=m[j+1];data[t++]=m[j+2]}
        data.set(c,t);t+=4;
      }
      gl.bindBuffer(gl.ARRAY_BUFFER,g.pb);point(pos,3,0,0);
      gl.bindBuffer(gl.ARRAY_BUFFER,g.nb);point(normal,3,0,0);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,g.ib);
      upload(t);
      for(let i=0;i<4;i++){point(matrix[i],3,64,i*12);instances.vertexAttribDivisorANGLE(matrix[i],1)}
      point(tint,4,64,48);instances.vertexAttribDivisorANGLE(tint,1);
      instances.drawElementsInstancedANGLE(gl.TRIANGLES,g.count,gl.UNSIGNED_SHORT,0,group.length);
    }
    function stream(list){
      reserve(list.reduce((sum,q)=>sum+q.g.count*10,0));
      let at=0;
      for(const {m,c,g} of list){
        const ix=1/Math.max(1e-8,m[0]**2+m[1]**2+m[2]**2);
        const iy=1/Math.max(1e-8,m[4]**2+m[5]**2+m[6]**2);
        const iz=1/Math.max(1e-8,m[8]**2+m[9]**2+m[10]**2);
        for(const index of g.indices){
          const k=index*3,x=g.positions[k],y=g.positions[k+1],z=g.positions[k+2];
          const nx=g.normals[k]*ix,ny=g.normals[k+1]*iy,nz=g.normals[k+2]*iz;
          for(let j=0;j<3;j++)data[at++]=m[j]*x+m[4+j]*y+m[8+j]*z+m[12+j];
          for(let j=0;j<3;j++)data[at++]=m[j]*nx+m[4+j]*ny+m[8+j]*nz;
          data.set(c,at);at+=4;
        }
      }
      upload(at);point(pos,3,40,0);point(normal,3,40,12);point(tint,4,40,24);
      gl.drawArrays(gl.TRIANGLES,0,at/10);
    }
    function draw(list,view){
      if(!list.length)return 0;
      gl.useProgram(program);gl.uniformMatrix4fv(vp,false,view);
      let calls=0;
      const opaque=new Map(),alpha=[];
      for(const q of list){
        if(q.c[3]<1){alpha.push(q);continue}
        if(!opaque.has(q.g))opaque.set(q.g,[]);
        opaque.get(q.g).push(q);
      }
      // All scene cameras look toward -Z. Depth test remains enabled for
      // transparent pieces so distant decals never tint foreground actors.
      alpha.sort((a,b)=>a.m[14]-b.m[14]);
      if(instances){
        for(const batch of opaque.values()){emit(batch);calls++}
      }else if(opaque.size){
        stream(Array.from(opaque.values()).flat());calls++;
      }
      if(alpha.length){
        gl.depthMask(false);
        if(instances){
          let batch=[];
          for(const obj of alpha){
            if(batch.length&&batch[0].g!==obj.g){emit(batch);calls++;batch=[]}
            batch.push(obj);
          }
          emit(batch);
        }else stream(alpha);
        gl.depthMask(true);calls++;
      }
      if(instances)for(const key of [...matrix,tint]){
        instances.vertexAttribDivisorANGLE(key,0);gl.disableVertexAttribArray(key);
      }
      peak=Math.max(peak,submitted);
      return calls;
    }
    return {draw,begin(){submitted=0},stats:()=>({path:instances?'instanced':'portable',
      submittedBytes:submitted,peakBytes:peak,allocatedBytes:allocated,stagingBytes:data.byteLength}),
      destroy(){gl.deleteBuffer(buffer);gl.deleteProgram(program);data=new Float32Array(0);allocated=0}};
  }
  root.WCBatches=Object.freeze({create});
})(globalThis);
