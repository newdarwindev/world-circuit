/* Dependency-free shared 3D quad projector and local-content renderer. */
(function (root) {
  'use strict';

  const MAX_TEXTURES = 3;
  const MAX_SIDE = 1024;
  const FLAT_CELLS = 8;

  function points4(points) {
    if (!Array.isArray(points) || points.length !== 4) return null;
    const out = [];
    for (const p of points) {
      if (!Array.isArray(p) || p.length < 2 || !Number.isFinite(p[0]) || !Number.isFinite(p[1])) return null;
      out.push([p[0], p[1]]);
    }
    return out;
  }

  function homography(quad) {
    const q = points4(quad);
    if (!q) return null;
    const [p0, p1, p2, p3] = q;
    const dx1 = p1[0] - p2[0], dx2 = p3[0] - p2[0];
    const dx3 = p0[0] - p1[0] + p2[0] - p3[0];
    const dy1 = p1[1] - p2[1], dy2 = p3[1] - p2[1];
    const dy3 = p0[1] - p1[1] + p2[1] - p3[1];
    let g = 0, h = 0;
    if (Math.abs(dx3) + Math.abs(dy3) > 1e-10) {
      const den = dx1 * dy2 - dx2 * dy1;
      if (Math.abs(den) < 1e-12) return null;
      g = (dx3 * dy2 - dx2 * dy3) / den;
      h = (dx1 * dy3 - dx3 * dy1) / den;
    }
    const m = [
      p1[0] - p0[0] + g * p1[0], p3[0] - p0[0] + h * p3[0], p0[0],
      p1[1] - p0[1] + g * p1[1], p3[1] - p0[1] + h * p3[1], p0[1],
      g, h, 1
    ];
    const det = m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6]);
    if (!Number.isFinite(det) || Math.abs(det) < 1e-12) return null;
    const inv = [
      (m[4]*m[8]-m[5]*m[7])/det, (m[2]*m[7]-m[1]*m[8])/det, (m[1]*m[5]-m[2]*m[4])/det,
      (m[5]*m[6]-m[3]*m[8])/det, (m[0]*m[8]-m[2]*m[6])/det, (m[2]*m[3]-m[0]*m[5])/det,
      (m[3]*m[7]-m[4]*m[6])/det, (m[1]*m[6]-m[0]*m[7])/det, (m[0]*m[4]-m[1]*m[3])/det
    ];
    return { forward: m, inverse: inv };
  }

  function mapH(m, u, v) {
    const den = m[6] * u + m[7] * v + m[8];
    if (!Number.isFinite(den) || Math.abs(den) < 1e-12) return null;
    return [(m[0]*u + m[1]*v + m[2])/den, (m[3]*u + m[4]*v + m[5])/den];
  }

  function project(vp, quad, rect) {
    if (!vp || vp.length !== 16 || !quad || quad.length !== 4 || !rect) return null;
    const x = Number(rect.x) || 0, y = Number(rect.y) || 0;
    const width = Number(rect.width), height = Number(rect.height);
    if (!(width > 0 && height > 0) || !quad.every(p => Array.isArray(p) && p.length >= 3 && p.slice(0,3).every(Number.isFinite))) return null;
    const clip = quad.map(p => {
      const X=p[0], Y=p[1], Z=p[2];
      return [vp[0]*X+vp[4]*Y+vp[8]*Z+vp[12], vp[1]*X+vp[5]*Y+vp[9]*Z+vp[13],
              vp[2]*X+vp[6]*Y+vp[10]*Z+vp[14], vp[3]*X+vp[7]*Y+vp[11]*Z+vp[15]];
    });
    if (clip.some(c => !c.every(Number.isFinite) || c[3] <= 1e-9)) return null;
    const outside = [
      c => c[0] < -c[3], c => c[0] > c[3], c => c[1] < -c[3], c => c[1] > c[3],
      c => c[2] < -c[3], c => c[2] > c[3]
    ];
    if (outside.some(test => clip.every(test))) return null;
    return clip.map(c => [x + (c[0]/c[3] + 1) * width * 0.5,
                          y + (1 - c[1]/c[3]) * height * 0.5]);
  }

  function uv(screenQuad, x, y) {
    const H = homography(screenQuad);
    if (!H || !Number.isFinite(x) || !Number.isFinite(y)) return null;
    const m=H.inverse, den=m[6]*x+m[7]*y+m[8];
    if (!Number.isFinite(den) || Math.abs(den)<1e-12) return null;
    const u=(m[0]*x+m[1]*y+m[2])/den, v=(m[3]*x+m[4]*y+m[5])/den;
    const epsilon=1e-8;
    if (!Number.isFinite(u)||!Number.isFinite(v)||u < -epsilon||u > 1+epsilon||v < -epsilon||v > 1+epsilon) return null;
    return {x:Math.max(0,Math.min(1,u)),y:Math.max(0,Math.min(1,v))};
  }

  function flat(ctx, source, screenQuad) {
    const H=homography(screenQuad);
    const sw=source && (source.naturalWidth || source.videoWidth || source.width);
    const sh=source && (source.naturalHeight || source.videoHeight || source.height);
    if (!ctx || !H || !(sw>0&&sh>0) || typeof ctx.drawImage!=='function') return 0;
    const C=FLAT_CELLS;
    const get=(u,v)=>mapH(H.forward,u,v);
    let count=0;
    const transform=typeof ctx.getTransform==='function'?ctx.getTransform():{a:1,b:0,c:0,d:1,e:0,f:0};
    for(let j=0;j<C;j++) for(let i=0;i<C;i++) {
      const u0=i/C,u1=(i+1)/C,v0=j/C,v1=(j+1)/C;
      const cells=[[[u0,v0],[u1,v0],[u1,v1]],[[u0,v0],[u1,v1],[u0,v1]]];
      for(const tri of cells){
        const dst=tri.map(p=>get(p[0],p[1]));
        if(dst.some(p=>!p)) continue;
        const s0=[tri[0][0]*sw,tri[0][1]*sh],s1=[tri[1][0]*sw,tri[1][1]*sh],s2=[tri[2][0]*sw,tri[2][1]*sh];
        const den=(s1[0]-s0[0])*(s2[1]-s0[1])-(s2[0]-s0[0])*(s1[1]-s0[1]);
        if(Math.abs(den)<1e-9) continue;
        const a=((dst[1][0]-dst[0][0])*(s2[1]-s0[1])-(dst[2][0]-dst[0][0])*(s1[1]-s0[1]))/den;
        const c=((s1[0]-s0[0])*(dst[2][0]-dst[0][0])-(s2[0]-s0[0])*(dst[1][0]-dst[0][0]))/den;
        const b=((dst[1][1]-dst[0][1])*(s2[1]-s0[1])-(dst[2][1]-dst[0][1])*(s1[1]-s0[1]))/den;
        const d=((s1[0]-s0[0])*(dst[2][1]-dst[0][1])-(s2[0]-s0[0])*(dst[1][1]-dst[0][1]))/den;
        const e=dst[0][0]-a*s0[0]-c*s0[1], f=dst[0][1]-b*s0[0]-d*s0[1];
        ctx.save();
        try {
          ctx.beginPath();ctx.moveTo(dst[0][0],dst[0][1]);ctx.lineTo(dst[1][0],dst[1][1]);ctx.lineTo(dst[2][0],dst[2][1]);ctx.closePath();ctx.clip();
          ctx.setTransform(transform.a*a+transform.c*b, transform.b*a+transform.d*b,
                           transform.a*c+transform.c*d, transform.b*c+transform.d*d,
                           transform.a*e+transform.c*f+transform.e, transform.b*e+transform.d*f+transform.f);
          ctx.drawImage(source,0,0);
          count++;
        } finally { ctx.restore(); }
      }
    }
    return count;
  }

  function mount(gl) {
    if (!gl || typeof gl.createShader!=='function') throw new TypeError('WCProjector.mount requires a WebGL1 context');
    const vertex=`attribute vec3 a_position;attribute vec2 a_uv;uniform mat4 u_vp;varying vec2 v_uv;void main(){gl_Position=u_vp*vec4(a_position,1.0);v_uv=a_uv;}`;
    const fragment=`precision mediump float;uniform sampler2D u_texture;varying vec2 v_uv;void main(){gl_FragColor=texture2D(u_texture,v_uv);}`;
    let program=null,buffer=null,destroyed=false;
    const slots=new Map();
    let scratch=null;
    const stats={textureBytes:0,uploads:0,calls:0,triangles:0};
    function shader(type,source){
      const s=gl.createShader(type);gl.shaderSource(s,source);gl.compileShader(s);
      if(!gl.getShaderParameter(s,gl.COMPILE_STATUS)){const msg=gl.getShaderInfoLog(s)||'shader compile failed';gl.deleteShader(s);throw new Error(msg)}
      return s;
    }
    const vs=shader(gl.VERTEX_SHADER,vertex),fs=shader(gl.FRAGMENT_SHADER,fragment);
    try {
      program=gl.createProgram();gl.attachShader(program,vs);gl.attachShader(program,fs);gl.linkProgram(program);
      if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(program)||'program link failed');
      buffer=gl.createBuffer();
      if(!buffer)throw new Error('could not allocate projector vertex buffer');
    } catch(error) {
      if(program)gl.deleteProgram(program);gl.deleteShader(vs);gl.deleteShader(fs);throw error;
    }
    gl.deleteShader(vs);gl.deleteShader(fs);
    const pos=gl.getAttribLocation(program,'a_position'),tex=gl.getAttribLocation(program,'a_uv');
    const vpLoc=gl.getUniformLocation(program,'u_vp'),sampler=gl.getUniformLocation(program,'u_texture');
    function stateOfAttrib(index){
      if(index<0)return null;
      return {index,enabled:gl.getVertexAttrib(index,gl.VERTEX_ATTRIB_ARRAY_ENABLED),
        size:gl.getVertexAttrib(index,gl.VERTEX_ATTRIB_ARRAY_SIZE),type:gl.getVertexAttrib(index,gl.VERTEX_ATTRIB_ARRAY_TYPE),
        normalized:gl.getVertexAttrib(index,gl.VERTEX_ATTRIB_ARRAY_NORMALIZED),stride:gl.getVertexAttrib(index,gl.VERTEX_ATTRIB_ARRAY_STRIDE),
        buffer:gl.getVertexAttrib(index,gl.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING),pointer:gl.getVertexAttribOffset(index,gl.VERTEX_ATTRIB_ARRAY_POINTER)};
    }
    function restoreAttrib(a){
      if(!a)return;
      if(a.buffer){gl.bindBuffer(gl.ARRAY_BUFFER,a.buffer);gl.vertexAttribPointer(a.index,a.size,a.type,a.normalized,a.stride,a.pointer)}
      if(a.enabled)gl.enableVertexAttribArray(a.index);else gl.disableVertexAttribArray(a.index);
    }
    function sourceSize(source){
      const w=source&&(source.naturalWidth||source.videoWidth||source.width),h=source&&(source.naturalHeight||source.videoHeight||source.height);
      if(!(Number.isFinite(w)&&Number.isFinite(h)&&w>0&&h>0))throw new TypeError('source must be a non-empty Canvas or ImageBitmap');
      const scale=Math.min(1,MAX_SIDE/w,MAX_SIDE/h);
      return {w:Math.max(1,Math.floor(w*scale)),h:Math.max(1,Math.floor(h*scale)),scale};
    }
    function bounded(source,size){
      if(size.scale===1)return source;
      if(typeof document==='undefined')throw new Error('bounded texture resize requires a browser Canvas');
      if(!scratch)scratch=document.createElement('canvas');
      const c=scratch;c.width=size.w;c.height=size.h;
      const ctx=c.getContext('2d');ctx.clearRect(0,0,size.w,size.h);ctx.drawImage(source,0,0,size.w,size.h);return c;
    }
    function textureFor(id,version,source){
      if(!Number.isInteger(id)||id<0||id>=MAX_TEXTURES)throw new RangeError('texture id must be 0, 1 or 2');
      let slot=slots.get(id);
      const size=sourceSize(source);
      if(!slot){
        slot={texture:gl.createTexture(),version:undefined,source:null,w:0,h:0};
        if(!slot.texture)throw new Error('could not allocate projector texture');
        slots.set(id,slot);
      }
      if(!Object.is(slot.version,version)||slot.source!==source||slot.w!==size.w||slot.h!==size.h){
        const oldBytes=slot.w*slot.h*4;
        const image=bounded(source,size);
        const active=gl.getParameter(gl.ACTIVE_TEXTURE);
        gl.activeTexture(gl.TEXTURE0);
        const previous=gl.getParameter(gl.TEXTURE_BINDING_2D);
        const flip=gl.getParameter(gl.UNPACK_FLIP_Y_WEBGL);
        try {
          gl.bindTexture(gl.TEXTURE_2D,slot.texture);
          gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,false);
          gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);
          gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
          gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);
          gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
          gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
        } finally {
          gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,flip);
          gl.bindTexture(gl.TEXTURE_2D,previous);gl.activeTexture(active);
        }
        slot.version=version;slot.source=source;slot.w=size.w;slot.h=size.h;
        stats.textureBytes+=size.w*size.h*4-oldBytes;stats.uploads++;
      }
      return slot;
    }
    function draw({source,version=0,texture=null,vp,quad,id=0}={}){
      if(destroyed)throw new Error('projector has been destroyed');
      if(!vp||vp.length!==16||!quad||quad.length!==4)throw new TypeError('draw requires vp and four world-space vertices');
      const borrowed=texture!==null&&texture!==undefined;
      if(!Number.isInteger(id)||id<0||id>=MAX_TEXTURES)throw new RangeError('texture id must be 0, 1 or 2');
      const slot=borrowed?{texture}:textureFor(id,version,source);
      if(!slot.texture)throw new TypeError('draw requires source or a borrowed WebGLTexture');
      const values=[];
      // Canvas/ImageBitmap uploads use top-left origin (v=0 at top); borrowed
      // WebGL render targets use bottom-left origin (v=1 at top).
      const uv4=borrowed?[[0,1],[1,1],[1,0],[0,0]]:[[0,0],[1,0],[1,1],[0,1]];
      for(let i=0;i<4;i++){
        const p=quad[i];if(!Array.isArray(p)||p.length<3||!p.slice(0,3).every(Number.isFinite))throw new TypeError('quad vertices must be finite [x,y,z] arrays');
        values.push(p[0],p[1],p[2],uv4[i][0],uv4[i][1]);
      }
      const previousProgram=gl.getParameter(gl.CURRENT_PROGRAM);
      const previousArray=gl.getParameter(gl.ARRAY_BUFFER_BINDING);
      const previousActive=gl.getParameter(gl.ACTIVE_TEXTURE);
      const previousAttribs=[stateOfAttrib(pos),stateOfAttrib(tex)];
      const blend=gl.isEnabled(gl.BLEND),cull=gl.isEnabled(gl.CULL_FACE);
      const blendSrcRGB=gl.getParameter(gl.BLEND_SRC_RGB),blendDstRGB=gl.getParameter(gl.BLEND_DST_RGB);
      const blendSrcAlpha=gl.getParameter(gl.BLEND_SRC_ALPHA),blendDstAlpha=gl.getParameter(gl.BLEND_DST_ALPHA);
      const blendEqRGB=gl.getParameter(gl.BLEND_EQUATION_RGB),blendEqAlpha=gl.getParameter(gl.BLEND_EQUATION_ALPHA);
      gl.activeTexture(gl.TEXTURE0);const previousTexture=gl.getParameter(gl.TEXTURE_BINDING_2D);
      try {
        gl.useProgram(program);gl.bindBuffer(gl.ARRAY_BUFFER,buffer);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(values),gl.DYNAMIC_DRAW);
        gl.enableVertexAttribArray(pos);gl.vertexAttribPointer(pos,3,gl.FLOAT,false,20,0);
        gl.enableVertexAttribArray(tex);gl.vertexAttribPointer(tex,2,gl.FLOAT,false,20,12);
        gl.uniformMatrix4fv(vpLoc,false,new Float32Array(vp));gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,slot.texture);
        gl.uniform1i(sampler,0);gl.enable(gl.BLEND);gl.blendEquationSeparate(gl.FUNC_ADD,gl.FUNC_ADD);
        gl.blendFuncSeparate(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA,gl.ONE,gl.ONE_MINUS_SRC_ALPHA);gl.disable(gl.CULL_FACE);
        gl.drawArrays(gl.TRIANGLE_FAN,0,4);
        stats.calls++;stats.triangles+=2;
      } finally {
        gl.bindTexture(gl.TEXTURE_2D,previousTexture);gl.activeTexture(previousActive);
        restoreAttrib(previousAttribs[0]);restoreAttrib(previousAttribs[1]);gl.bindBuffer(gl.ARRAY_BUFFER,previousArray);
        gl.blendEquationSeparate(blendEqRGB,blendEqAlpha);gl.blendFuncSeparate(blendSrcRGB,blendDstRGB,blendSrcAlpha,blendDstAlpha);
        if(blend)gl.enable(gl.BLEND);else gl.disable(gl.BLEND);if(cull)gl.enable(gl.CULL_FACE);else gl.disable(gl.CULL_FACE);
        gl.useProgram(previousProgram);
      }
      return true;
    }
    function destroy(){
      if(destroyed)return;
      for(const slot of slots.values())gl.deleteTexture(slot.texture);
      slots.clear();stats.textureBytes=0;scratch=null;gl.deleteBuffer(buffer);gl.deleteProgram(program);destroyed=true;
    }
    function getStats(){return {textureBytes:stats.textureBytes,uploads:stats.uploads,calls:stats.calls,triangles:stats.triangles,
      textures:slots.size,destroyed};}
    return {draw,destroy,stats:getStats};
  }

  const api={mount,project,uv,flat};
  root.WCProjector=api;
  if(typeof module!=='undefined'&&module.exports)module.exports=api;
})(typeof globalThis!=='undefined'?globalThis:this);
