/* Original procedural 3D studio art. No external assets or runtime dependencies. */
(function (root) {
  'use strict';
  const PI = Math.PI;
  const V = (x,y,z)=>[x,y,z];
  const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
  function perspective(fov, aspect, near, far) {
    const f=1/Math.tan(fov/2), nf=1/(near-far);
    return new Float32Array([f/aspect,0,0,0, 0,f,0,0, 0,0,(far+near)*nf,-1, 0,0,2*far*near*nf,0]);
  }
  function lookAt(eye, center, up) {
    let zx=eye[0]-center[0],zy=eye[1]-center[1],zz=eye[2]-center[2];
    let n=Math.hypot(zx,zy,zz)||1; zx/=n;zy/=n;zz/=n;
    let xx=up[1]*zz-up[2]*zy,xy=up[2]*zx-up[0]*zz,xz=up[0]*zy-up[1]*zx;
    n=Math.hypot(xx,xy,xz)||1;xx/=n;xy/=n;xz/=n;
    const yx=zy*xz-zz*xy, yy=zz*xx-zx*xz, yz=zx*xy-zy*xx;
    return new Float32Array([xx,yx,zx,0, xy,yy,zy,0, xz,yz,zz,0,
      -(xx*eye[0]+xy*eye[1]+xz*eye[2]),-(yx*eye[0]+yy*eye[1]+yz*eye[2]),-(zx*eye[0]+zy*eye[1]+zz*eye[2]),1]);
  }
  function model(pos, scale, ry, rx, rz) {
    const cy=Math.cos(ry||0),sy=Math.sin(ry||0),cx=Math.cos(rx||0),sx=Math.sin(rx||0),cz=Math.cos(rz||0),sz=Math.sin(rz||0);
    const r00=cy*cz, r01=-cy*sz, r02=sy;
    const r10=sx*sy*cz+cx*sz, r11=-sx*sy*sz+cx*cz,r12=-sx*cy;
    const r20=-cx*sy*cz+sx*sz,r21=cx*sy*sz+sx*cz,r22=cx*cy;
    return new Float32Array([r00*scale[0],r10*scale[0],r20*scale[0],0,
      r01*scale[1],r11*scale[1],r21*scale[1],0,
      r02*scale[2],r12*scale[2],r22*scale[2],0,pos[0],pos[1],pos[2],1]);
  }
  function geometry(gl, kind, detail) {
    const p=[], n=[], ix=[];
    if(kind==='box') {
      const faces=[[[0,0,1],[-1,-1,1],[1,-1,1],[1,1,1],[-1,1,1]],[[0,0,-1],[1,-1,-1],[-1,-1,-1],[-1,1,-1],[1,1,-1]],
        [[1,0,0],[1,-1,1],[1,-1,-1],[1,1,-1],[1,1,1]],[[-1,0,0],[-1,-1,-1],[-1,-1,1],[-1,1,1],[-1,1,-1]],
        [[0,1,0],[-1,1,1],[1,1,1],[1,1,-1],[-1,1,-1]],[[0,-1,0],[-1,-1,-1],[1,-1,-1],[1,-1,1],[-1,-1,1]]];
      faces.forEach(f=>{const b=p.length/3;for(let i=1;i<5;i++){p.push(f[i][0],f[i][1],f[i][2]);n.push(...f[0]);}ix.push(b,b+1,b+2,b,b+2,b+3);});
    } else {
      const rings=Math.max(3,detail), seg=Math.max(6,detail*2);
      for(let y=0;y<=rings;y++){const lat=-PI/2+PI*y/rings,cl=Math.cos(lat),sl=Math.sin(lat);for(let x=0;x<=seg;x++){const a=2*PI*x/seg;const nx=cl*Math.cos(a),ny=sl,nz=cl*Math.sin(a);p.push(nx,ny,nz);n.push(nx,ny,nz);}}
      for(let y=0;y<rings;y++)for(let x=0;x<seg;x++){const a=y*(seg+1)+x,b=a+seg+1;ix.push(a,b,a+1,b,b+1,a+1);}
    }
    const pb=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,pb);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(p),gl.STATIC_DRAW);
    const nb=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,nb);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(n),gl.STATIC_DRAW);
    const ib=gl.createBuffer();gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,ib);gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(ix),gl.STATIC_DRAW);
    return {pb,nb,ib,count:ix.length,triangles:ix.length/3,positions:p,normals:n,indices:ix};
  }
  const VS=`attribute vec3 aPosition; attribute vec3 aNormal; attribute vec4 aColor; uniform mat4 uVP; varying vec3 vN; varying vec4 vColor; void main(){vColor=aColor;vN=aNormal;gl_Position=uVP*vec4(aPosition,1.);}`;
  const FS=`precision mediump float; uniform vec3 uLight; uniform vec3 uFill; varying vec3 vN; varying vec4 vColor; void main(){vec3 n=normalize(vN);float d=max(dot(n,normalize(-uLight)),0.);float f=max(dot(n,normalize(-uFill)),0.);float rim=pow(1.-max(dot(n,normalize(vec3(0.0,0.2,1.0))),0.),2.0);float l=.52+.46*d+.23*f;gl_FragColor=vec4(vColor.rgb*l+vec3(1.0,.43,.19)*rim*.20,vColor.a);}`;
  const PALETTE={
    fox:{coat:[.91,.39,.20,1],cream:[1,.83,.62,1],dark:[.25,.14,.13,1],accent:[.96,.68,.24,1],eye:[.09,.12,.17,1]},
    owl:{coat:[.55,.36,.27,1],cream:[.93,.78,.57,1],dark:[.19,.13,.16,1],accent:[.83,.50,.18,1],eye:[.10,.17,.20,1]},
    beetle:{coat:[.17,.50,.45,1],cream:[.52,.79,.68,1],dark:[.10,.24,.25,1],accent:[.91,.62,.26,1],eye:[.08,.14,.18,1]},
    otter:{coat:[.48,.32,.25,1],cream:[.89,.71,.52,1],dark:[.19,.13,.12,1],accent:[.34,.67,.64,1],eye:[.08,.12,.15,1]},
    cat:{coat:[.72,.64,.57,1],cream:[.98,.85,.72,1],dark:[.24,.21,.23,1],accent:[.77,.43,.49,1],eye:[.08,.14,.16,1]}
    ,lion:{coat:[.83,.48,.20,1],cream:[1,.82,.51,1],dark:[.25,.13,.11,1],accent:[.94,.70,.28,1],eye:[.10,.15,.17,1]},
    frog:{coat:[.24,.76,.59,1],cream:[.76,.94,.77,1],dark:[.12,.31,.29,1],accent:[1,.78,.31,1],eye:[.08,.19,.22,1]},
    courier:{coat:[.61,.37,.22,1],cream:[.94,.75,.49,1],dark:[.20,.18,.22,1],accent:[.18,.67,.62,1],eye:[.08,.15,.19,1]},
    orb:{coat:[.49,.34,.76,1],cream:[.82,.84,1,1],dark:[.12,.14,.27,1],accent:[.28,.89,.89,1],eye:[.08,.14,.25,1]},
    gecko:{coat:[.31,.70,.45,1],cream:[.82,.86,.52,1],dark:[.15,.32,.22,1],accent:[.96,.72,.29,1],eye:[.08,.16,.15,1]},
    climber:{coat:[.43,.65,.42,1],cream:[.87,.83,.62,1],dark:[.18,.25,.26,1],accent:[1,.55,.23,1],eye:[.07,.15,.16,1]},
    striker:{coat:[.16,.58,.85,1],cream:[.83,.94,1,1],dark:[.08,.20,.35,1],accent:[1,.78,.22,1],eye:[.06,.14,.22,1]},
    striker2:{coat:[.94,.38,.38,1],cream:[1,.87,.78,1],dark:[.30,.12,.15,1],accent:[.98,.77,.28,1],eye:[.10,.14,.20,1]},
    director:{coat:[.30,.46,.77,1],cream:[.90,.82,.66,1],dark:[.15,.15,.28,1],accent:[.98,.68,.32,1],eye:[.08,.16,.24,1]},
    ollo:{coat:[.37,.80,.69,1],cream:[.90,.96,.81,1],dark:[.10,.23,.29,1],accent:[.97,.50,.43,1],eye:[.08,.14,.20,1]}
  };
  const GAME_ART={
    G01:{actors:['frog','cat'],actor:'frog',stage:'city gate',prop:'portal',sky:[.06,.18,.31,1],wall:[.09,.30,.40,1],floor:[.10,.43,.48,1],window:[.16,.63,.70,1],accent:[.31,.93,.83,1],reaction:{enter:['wave','delighted'],jump:['reach','focused'],win:['celebrate','delighted']}},
    G02:{actors:['courier'],actor:'courier',stage:'sunlit parcel depot',prop:'parcel',sky:[.83,.72,.54,1],wall:[.40,.35,.31,1],floor:[.45,.40,.32,1],window:[.98,.81,.55,1],accent:[.14,.69,.62,1],reaction:{deliver:['present','delighted'],carry:['reach','focused'],win:['wave','delighted']}},
    G03:{actors:['orb'],actor:'orb',stage:'mutation observatory',prop:'crystal',sky:[.17,.10,.34,1],wall:[.26,.17,.43,1],floor:[.30,.22,.50,1],window:[.50,.38,.73,1],accent:[.85,.50,.98,1],reaction:{mutate:['celebrate','delighted'],shift:['mimic','focused'],win:['celebrate','delighted']}},
    G04:{actors:['owl','lion'],actor:'owl',stage:'twilight tag arena',prop:'tag',sky:[.24,.18,.36,1],wall:[.34,.24,.43,1],floor:[.27,.36,.50,1],window:[.98,.61,.36,1],accent:[1,.80,.27,1],reaction:{tag:['reach','focused'],caught:['think','concerned'],win:['wave','delighted']}},
    G05:{actors:['climber'],actor:'climber',stage:'ember ridge',prop:'lava',sky:[.23,.12,.22,1],wall:[.38,.20,.27,1],floor:[.44,.22,.24,1],window:[.98,.43,.21,1],accent:[1,.54,.23,1],reaction:{jump:['reach','focused'],land:['present','delighted'],win:['celebrate','delighted']}},
    G06:{actors:['striker','striker2'],actor:'striker',stage:'coastal ball court',prop:'ball',sky:[.14,.43,.67,1],wall:[.19,.50,.62,1],floor:[.18,.51,.54,1],window:[.68,.87,.91,1],accent:[1,.78,.21,1],reaction:{throw:['present','focused'],hit:['reach','delighted'],win:['celebrate','delighted']}},
    G07:{actors:['gecko','frog'],actor:'gecko',stage:'folding sky bridge',prop:'bridge',sky:[.15,.27,.45,1],wall:[.20,.37,.53,1],floor:[.27,.45,.50,1],window:[.62,.84,.90,1],accent:[.31,.91,.79,1],reaction:{cross:['reach','focused'],look:['think','curious'],win:['celebrate','delighted']}},
    G08:{actors:['director','ollo'],actor:'director',stage:'marquee studio stage',prop:'slate',sky:[.19,.14,.30,1],wall:[.36,.24,.45,1],floor:[.29,.25,.42,1],window:[.97,.66,.38,1],accent:[1,.73,.32,1],reaction:{cut:['present','focused'],take:['wave','delighted'],win:['celebrate','delighted']}}
  };
  function mount(canvas, options) {
    options=options||{}; let gl=null;try{gl=canvas.getContext('webgl',{alpha:true,antialias:true,premultipliedAlpha:false,preserveDrawingBuffer:!!options.preserveDrawingBuffer});}catch(_){gl=null;}
    const initialArt=GAME_ART[options.game||'G08']||GAME_ART.G08, requestedActors=options.actors||options.pair;
    let customRoster=Array.isArray(requestedActors),customRoom=typeof options.room==='string'; const customActor=typeof options.actor==='string';
    let ctx2=null, failed=false, alive=true, raf=0, time=0, frozenTime=0, last=0, frameN=0, renderN=0, frameSum=0, frameMax=0, frameDeltas=[],batchBytes=0,triangles=0,calls=0,fallbackCanvas=null,manuallyHidden=options.visible===false;
    const started=typeof performance!=='undefined'?performance.now():Date.now();
    const state={game:options.game||'G08',room:options.room||'game',emotion:options.emotion||'curious',pose:options.pose||'idle',actor:options.actor||initialArt.actor,actors:requestedActors||initialArt.actors,framing:options.framing||'wide',direction:options.direction||'up',split:!!options.split,transparent:options.transparent===undefined?!!options.actorOnly:!!options.transparent,actorOnly:!!options.actorOnly,seed:options.seed||1,view:options.view||0,playPoint:null,manualTime:null,paused:!!options.paused,reducedMotion:!!options.reducedMotion,visible:options.visible!==false,shadows:options.shadows===undefined?(options.detail||'near')!=='far':!!options.shadows,detail:options.detail||'near'};
    let program, loc={}, meshes={}, observer=null, dpr=1, commands=[], batchBuffer;
    function setup(){
      const sh=(type,src)=>{const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s));return s;};
      program=gl.createProgram();gl.attachShader(program,sh(gl.VERTEX_SHADER,VS));gl.attachShader(program,sh(gl.FRAGMENT_SHADER,FS));gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program));gl.useProgram(program);
      loc={p:gl.getAttribLocation(program,'aPosition'),n:gl.getAttribLocation(program,'aNormal'),color:gl.getAttribLocation(program,'aColor'),vp:gl.getUniformLocation(program,'uVP'),l:gl.getUniformLocation(program,'uLight'),fill:gl.getUniformLocation(program,'uFill')};
      meshes.ball=geometry(gl,'ball',state.detail==='far'?3:state.detail==='mid'?5:8);meshes.box=geometry(gl,'box',1);batchBuffer=gl.createBuffer();gl.enable(gl.DEPTH_TEST);gl.enable(gl.CULL_FACE);gl.cullFace(gl.BACK);gl.enable(gl.BLEND);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
    }
    function fallback(){failed=true;try{ctx2=canvas.getContext('2d');}catch(_){ctx2=null;}if(!ctx2&&root.document){fallbackCanvas=root.document.createElement('canvas');fallbackCanvas.setAttribute('aria-hidden','true');fallbackCanvas.style.cssText='position:fixed;pointer-events:none;z-index:2147483647;';root.document.body.appendChild(fallbackCanvas);ctx2=fallbackCanvas.getContext('2d');}}
    if(gl)try{setup();}catch(_){fallback();}else fallback();
    const onContextLost=event=>{event.preventDefault();if(!alive)return;gl=null;fallback();resize();schedule();};
    const onDocumentVisibility=()=>{if(root.document.hidden)setVisible(false,true);else if(!manuallyHidden)setVisible(true,true);};
    canvas.addEventListener('webglcontextlost',onContextLost);
    if(root.document)root.document.addEventListener('visibilitychange',onDocumentVisibility);
    function draw(kind,pos,scale,color,ry,rx,rz){commands.push({g:meshes[kind],m:model(pos,scale,ry,rx,rz),c:color});}
    function flush(vp){if(!commands.length)return;const data=[];for(const q of commands){const g=q.g;
        for(let i=0;i<g.indices.length;i++){const k=g.indices[i]*3,x=g.positions[k],y=g.positions[k+1],z=g.positions[k+2],nx=g.normals[k],ny=g.normals[k+1],nz=g.normals[k+2],m=q.m;
          data.push(m[0]*x+m[4]*y+m[8]*z+m[12],m[1]*x+m[5]*y+m[9]*z+m[13],m[2]*x+m[6]*y+m[10]*z+m[14],m[0]*nx+m[4]*ny+m[8]*nz,m[1]*nx+m[5]*ny+m[9]*nz,m[2]*nx+m[6]*ny+m[10]*nz,...q.c);
        }triangles+=g.triangles;}
      gl.bindBuffer(gl.ARRAY_BUFFER,batchBuffer);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(data),gl.DYNAMIC_DRAW);batchBytes=data.length*4;const stride=40;gl.enableVertexAttribArray(loc.p);gl.vertexAttribPointer(loc.p,3,gl.FLOAT,false,stride,0);gl.enableVertexAttribArray(loc.n);gl.vertexAttribPointer(loc.n,3,gl.FLOAT,false,stride,12);gl.enableVertexAttribArray(loc.color);gl.vertexAttribPointer(loc.color,4,gl.FLOAT,false,stride,24);gl.uniformMatrix4fv(loc.vp,false,vp);gl.drawArrays(gl.TRIANGLES,0,data.length/10);calls++;commands=[];
    }
    function sphere(pos,scale,color,ry,rx,rz){draw('ball',pos,scale,color,ry,rx,rz);} function box(pos,scale,color,ry,rx,rz){draw('box',pos,scale,color,ry,rx,rz);}
    function animal(type,x,z,s,phase,now,active){const pose=active?state.pose:type==='cat'?'think':type==='beetle'?'present':'idle',c=PALETTE[type]||PALETTE.fox, w=Math.sin(now*2.1+phase), blink=(((now+phase*.37+1.3)%3.4+3.4)%3.4)<.12?.10:1;
      const bob=Math.sin(now*2.2+phase)*.035-(pose==='mimic'&&state.direction==='down'?.14:0), gesture=pose==='wave'?Math.sin(now*5+phase)*.45:pose==='reach'||pose==='present'?.42:pose==='celebrate'?.55:pose==='think'?.18:pose==='mimic'?(state.direction==='left'?.32:state.direction==='right'?.32:state.direction==='down'?-.20:.38):0;
      const gazeX=pose==='mimic'?({left:-.055,right:.055,up:0,down:0}[state.direction]||0):pose==='reach'?.035:state.emotion==='curious'?.025:0;
      const gazeY=pose==='think'?.035:state.emotion==='curious'?.018:0;
      if(type==='orb'){
        const float=Math.sin(now*1.8+phase)*.13+(pose==='celebrate'?.10:0),spin=now*.45+phase,tilt=pose==='reach'?.20:pose==='think'?-.10:pose==='celebrate'?Math.sin(now*4+phase)*.20:pose==='mimic'?({left:-.24,right:.24,down:.10,up:-.10}[state.direction]||0):Math.sin(now*1.4+phase)*.025;
        sphere([x,1.35*s+float,z],[.70*s,.70*s,.58*s],c.coat,0,0,spin*.08+tilt);sphere([x,1.38*s+float,z+.50*s],[.52*s,.40*s,.12*s],c.dark,0,0,tilt);sphere([x,1.41*s+float,z+.585*s],[.42*s,.29*s,.055*s],c.cream,0,0,tilt);
        for(const side of [-1,1]){sphere([x+side*.17*s,1.43*s+float,z+.638*s],[.105*s,.15*s,.045*s],c.accent);sphere([x+side*.17*s,1.43*s+float,z+.674*s],[.047*s,.083*s,.027*s],c.eye);sphere([x+side*.145*s,1.47*s+float,z+.697*s],[.018*s,.025*s,.012*s],[1,1,1,1]);sphere([x+side*.69*s,1.36*s+float,z],[.20*s,.28*s,.20*s],c.dark,0,0,spin);sphere([x+side*.79*s,1.36*s+float,z+.02*s],[.11*s,.17*s,.11*s],c.accent,0,0,spin);}
        box([x-.20*s,1.08*s+float,z+.64*s],[.12*s,.025*s,.02*s],c.accent,0,0,.05);sphere([x,2.08*s+float,z],[.07*s,.17*s,.07*s],c.dark);sphere([x,2.23*s+float,z],[.12*s,.12*s,.12*s],c.accent);sphere([x,2.23*s+float,z+.10*s],[.045*s,.045*s,.045*s],[1,.72,.28,1]);
        for(const side of [-1,1])sphere([x+side*.32*s,.62*s+float,z],[.21*s,.12*s,.25*s],c.dark,0,0,side*w*.1);return;
      }
      sphere([x,1.05*s+bob,z],[type==='owl'?.49*s:type==='lion'?.48*s:type==='frog'?.52*s:type==='gecko'||type==='climber'?.38*s:.43*s,.58*s,type==='owl'?.40*s:type==='frog'?.38*s:.30*s],c.coat);sphere([x,.77*s+bob,z+.015],[.32*s,.30*s,.24*s],c.cream);
      if(type==='lion'){sphere([x,1.76*s+bob,z-.06*s],[.60*s,.55*s,.43*s],[.51,.23,.13,1]);for(let k=0;k<6;k++){const a=k*PI/3;sphere([x+Math.cos(a)*.43*s,1.77*s+bob+Math.sin(a)*.40*s,z-.005*s],[.17*s,.20*s,.16*s],[.65,.29,.14,1]);}}
      sphere([x,1.78*s+bob,z+.04*s],[type==='owl'?.49*s:type==='lion'?.43*s:.44*s,type==='beetle'?.35*s:.42*s,type==='owl'?.40*s:.38*s],type==='lion'?c.cream:c.coat);
      // cheek tufts, muzzle and dark button nose
      if(type==='owl')sphere([x,1.78*s+bob,z+.365*s],[.36*s,.31*s,.11*s],c.cream);
      if(type==='lion')sphere([x,1.61*s+bob,z+.385*s],[.27*s,.21*s,.12*s],c.cream);
      if(!['owl','beetle','frog','gecko','courier','striker','striker2','director','ollo'].includes(type)){sphere([x-.22*s,1.57*s+bob,z+.31*s],[.22*s,.19*s,.12*s],c.cream);sphere([x+.22*s,1.57*s+bob,z+.31*s],[.22*s,.19*s,.12*s],c.cream);}
      if(type==='owl'){sphere([x,1.56*s+bob,z+.43*s],[.105*s,.10*s,.085*s],c.accent);sphere([x,1.48*s+bob,z+.50*s],[.06*s,.045*s,.045*s],c.accent);}
      else if(type==='beetle'){sphere([x,1.54*s+bob,z+.34*s],[.11*s,.08*s,.10*s],c.dark);sphere([x,1.48*s+bob,z+.42*s],[.06*s,.045*s,.045*s],c.accent);}
      else if(type==='frog'){
        const grinY=1.74*s+bob;
        if(state.emotion==='delighted'||state.emotion==='happy')sphere([x,grinY,z+.405*s],[.24*s,.075*s,.07*s],c.dark);
        else box([x,grinY,z+.405*s],[.25*s,.016*s,.018*s],c.dark,0,0,state.emotion==='concerned'?.12:0);
        sphere([x,grinY-.045*s,z+.462*s],[.20*s,.035*s,.035*s],c.cream);
        for(const side of [-1,1])sphere([x+side*.12*s,1.65*s+bob,z+.32*s],[.02*s,.02*s,.018*s],c.dark);
      }
      else if(type==='gecko'||type==='climber'){
        sphere([x,1.52*s+bob,z+.38*s],[.23*s,.10*s,.095*s],c.cream);
        for(const side of [-1,1])sphere([x+side*.09*s,1.58*s+bob,z+.455*s],[.016*s,.012*s,.012*s],c.dark);
        if(state.emotion==='delighted'||state.emotion==='happy')sphere([x,1.45*s+bob,z+.46*s],[.12*s,.045*s,.028*s],c.dark);
        else box([x,1.45*s+bob,z+.46*s],[.12*s,.012*s,.014*s],c.dark,0,0,state.emotion==='concerned'?.12:0);
      }
      else if(type==='striker'||type==='striker2'){sphere([x,1.49*s+bob,z+.365*s],[.12*s,.08*s,.08*s],c.cream);sphere([x,1.54*s+bob,z+.435*s],[.040*s,.032*s,.03*s],c.dark);}
      else if(type==='courier'){sphere([x,1.49*s+bob,z+.37*s],[.15*s,.10*s,.08*s],c.cream);sphere([x,1.56*s+bob,z+.445*s],[.045*s,.035*s,.03*s],c.dark);}
      else if(type==='director'){sphere([x,1.48*s+bob,z+.365*s],[.13*s,.075*s,.08*s],c.cream);box([x,1.36*s+bob,z+.41*s],[.10*s,.012*s,.016*s],c.dark,0,0,.08);}
      else if(type==='ollo'){sphere([x,1.46*s+bob,z+.35*s],[.16*s,.10*s,.08*s],c.cream);sphere([x,1.50*s+bob,z+.425*s],[.04*s,.03*s,.025*s],c.dark);}
      else {sphere([x,1.48*s+bob,z+.40*s],[.20*s,.13*s,.14*s],c.cream);sphere([x,1.56*s+bob,z+.535*s],[.065*s,.05*s,.045*s],c.dark);}
      for(const side of [-1,1]){
        const ex=x+side*(type==='beetle'?.15:type==='frog'?.22:.19)*s;
        if(type==='owl')sphere([ex,1.83*s+bob,z+.44*s],[.145*s,.155*s,.075*s],c.accent);
        if(type==='frog')sphere([ex,2.09*s+bob,z+.20*s],[.18*s,.23*s,.19*s],c.coat);
        const eyeY=type==='frog'?2.18:1.83,eyeZ=type==='owl'?.50:type==='frog'?.36:.34;
        sphere([ex,eyeY*s+bob+gazeY*s,z+eyeZ*s],[type==='owl'?.108*s:type==='frog'?.15*s:.105*s,type==='owl'?.12*s:type==='frog'?.145*s:.11*s*blink,type==='owl'?.09*s:.055*s],type==='owl'?[1,.89,.55,1]:c.cream);
        sphere([ex+gazeX*s,eyeY*s+bob-.008*s+gazeY*s,z+(type==='owl'?.572:type==='frog'?.435:.385)*s],[type==='frog'?.064*s:.052*s,.071*s*blink,.031*s],c.eye);
        sphere([ex+gazeX*s-.020*s,eyeY*s+bob+.021*s+gazeY*s,z+(type==='owl'?.598:type==='frog'?.462:.409)*s],[.023*s,.026*s,.014*s],[1,1,.94,1]);
        const browTilt=state.emotion==='concerned'?side*.10:state.emotion==='focused'?-side*.08:state.emotion==='delighted'?side*-.08:0;
        if(type!=='owl'&&type!=='frog')sphere([ex,1.985*s+bob,z+.36*s],[.105*s,.027*s,.045*s],c.dark,0,0,browTilt);
        if(type==='fox'||type==='cat'){sphere([x+side*.30*s,2.14*s+bob,z+.02*s],[.18*s,.32*s,.13*s],c.coat,0,0,-side*.34);sphere([x+side*.30*s,2.16*s+bob,z+.13*s],[.095*s,.20*s,.07*s],c.accent,0,0,-side*.34);}
        else if(type==='owl'){sphere([ex,2.16*s+bob,z],[.15*s,.22*s,.14*s],c.coat,0,0,-side*.24);sphere([ex,2.24*s+bob,z+.08*s],[.07*s,.085*s,.05*s],c.accent);}
        else if(type==='lion'){sphere([x+side*.31*s,2.02*s+bob,z+.06*s],[.13*s,.17*s,.12*s],c.coat);}
        else if(type==='courier'){
          const point=pose==='reach'||pose==='present'||pose==='wave'?(side>0?-.70:.26):pose==='mimic'&&state.direction==='left'?(side<0?.70:-.25):pose==='mimic'&&state.direction==='right'?(side>0?-.70:.25):pose==='think'?side*.36:pose==='celebrate'?side*.14:side*.10;
          sphere([x+side*.25*s,2.12*s+bob,z],[.22*s,.49*s,.11*s],c.coat,0,0,point);
          sphere([x+side*.25*s,2.13*s+bob,z+.09*s],[.12*s,.35*s,.035*s],c.accent,0,0,point);
        }
        if(type==='beetle'){sphere([x+side*.13*s,2.07*s+bob,z],[.045*s,.21*s,.045*s],c.dark,0,0,-side*.38);sphere([x+side*.18*s,2.25*s+bob,z],[.075*s,.075*s,.075*s],c.accent);}
        const raised=(pose==='wave'&&side>0)||(pose==='celebrate')||(pose==='present'&&side>0)||(pose==='reach'&&side>0)||(pose==='mimic'&&(state.direction==='up'||(state.direction==='left'&&side<0)||(state.direction==='right'&&side>0)));
        const armY=(1.12+(raised?.58:gesture*.3))*s+bob, armX=x+side*(.48+(raised?.1:gesture*.42))*s, armR=side*(raised?-.42:.18+gesture*.2);
        const elbowX=armX+side*.045*s,elbowY=armY-.22*s+gesture*.08*s,pawColor=type==='beetle'?c.accent:type==='lion'?c.dark:c.cream;
        sphere([armX,armY,z+.04*s],[.14*s,.25*s,.14*s],c.coat,0,0,armR);
        sphere([elbowX,elbowY,z+.10*s],[.12*s,.23*s,.12*s],c.coat,0,0,armR*.58);
        sphere([x+side*.39*s,1.30*s+bob,z+.03*s],[.18*s,.20*s,.16*s],c.coat,0,0,side*.12);
        sphere([elbowX,elbowY-.14*s,z+.15*s],[.13*s,.12*s,.12*s],pawColor);
        sphere([x+side*.23*s,.42*s,z+.015*s],[.14*s,.36*s,.15*s],c.dark,0,0,side*w*.15);
        if(type==='frog'){
          sphere([x+side*.25*s,.075*s,z+.08*s],[.27*s,.075*s,.30*s],c.coat,0,0,side*.12);
          for(let toe=0;toe<3;toe++)sphere([x+(side*(.14+toe*.10))*s,.067*s,z+(.30-toe*.025)*s],[.055*s,.045*s,.11*s],c.accent,0,0,side*.12);
        } else if(type==='gecko'||type==='climber'){
          sphere([x+side*.24*s,.072*s,z+.11*s],[.19*s,.072*s,.20*s],c.accent,0,0,side*.08);
          for(let toe=0;toe<3;toe++)sphere([x+side*(.14+toe*.07)*s,.065*s,z+(.26-toe*.018)*s],[.045*s,.038*s,.085*s],c.cream);
        } else {
          const foot=type==='courier'?.26:.19;
          sphere([x+side*.24*s,.075*s,z+.13*s],[foot*s,.075*s,.29*s],type==='courier'?c.accent:c.dark,0,0,side*.12);
          sphere([x+side*.24*s,.07*s,z+.36*s],[.065*s,.052*s,.11*s],c.cream);
        }
      }
      sphere([x+.51*s,1.0*s+bob,z-.12*s],[type==='cat'?.12:.09*s,type==='cat'?.18:.13*s,type==='cat'?.50:type==='gecko'||type==='climber'?.56:.28*s],c.coat,w*.3,0,0);
      if(type==='climber'){box([x-.39*s,1.17*s+bob,z-.08*s],[.21*s,.42*s,.24*s],c.dark,0,0,-.08);box([x,1.16*s+bob,z+.29*s],[.035*s,.36*s,.025*s],c.accent,0,0,-.38);box([x,1.52*s+bob,z+.34*s],[.22*s,.05*s,.035*s],c.cream,0,0,-.10);sphere([x+.27*s,1.18*s+bob,z+.30*s],[.09*s,.11*s,.035*s],[1,.77,.26,1]);sphere([x-.10*s,2.20*s+bob,z],[.36*s,.14*s,.32*s],c.accent,0,0,-.04);}
      if(type==='frog')for(let j=0;j<5;j++)sphere([x+((j%2?1:-1)*(.16+Math.floor(j/2)*.12))*s,1.03*s+bob,z+.292*s],[.035*s,.035*s,.018*s],c.accent);
      if(type==='courier'||type==='director'){
        sphere([x-.42*s,1.21*s+bob,z-.10*s],[.22*s,.40*s,.23*s],c.dark,0,0,-.12);
        box([x-.16*s,1.16*s+bob,z+.30*s],[.035*s,.35*s,.025*s],c.accent,0,0,-.42);
        if(type==='courier'){sphere([x,2.25*s+bob,z],[.39*s,.16*s,.32*s],c.accent,0,0,.06);box([x,2.20*s+bob,z+.31*s],[.46*s,.035*s,.15*s],c.accent);sphere([x+.30*s,1.30*s+bob,z+.32*s],[.15*s,.19*s,.07*s],[.91,.56,.27,1]);}
        else {sphere([x,2.20*s+bob,z],[.40*s,.13*s,.33*s],c.dark,0,0,-.08);box([x,2.25*s+bob,z+.24*s],[.40*s,.035*s,.10*s],c.accent);box([x+.56*s,1.07*s+bob,z+.18*s],[.29*s,.20*s,.05*s],c.dark,0,0,-.18);}
      }
      if(type==='striker'||type==='striker2'){sphere([x,1.15*s+bob,z+.285*s],[.245*s,.34*s,.075*s],c.coat.map((v,i)=>i===3?v:Math.min(1,v*1.16+.06)),0,0,.06);box([x,1.15*s+bob,z+.35*s],[.045*s,.31*s,.025*s],c.accent,0,0,-.24);box([x,2.05*s+bob,z+.08*s],[.34*s,.045*s,.045*s],c.cream,0,0,-.03);for(const side of [-1,1]){box([x+side*.22*s,.72*s,z+.12*s],[.14*s,.07*s,.20*s],c.accent,0,0,side*.12);sphere([x+side*.46*s,1.0*s+bob,z+.10*s],[.12*s,.11*s,.13*s],c.accent);}}
      if(type==='courier'){box([x+.41*s,1.05*s+bob,z+.23*s],[.27*s,.28*s,.22*s],[.91,.56,.27,1],0,0,.08);box([x+.41*s,1.05*s+bob,z+.35*s],[.045*s,.28*s,.015*s],[1,.85,.52,1]);}
      if(type==='ollo'){sphere([x,1.25*s+bob,z-.32*s],[.20*s,.34*s,.21*s],c.accent,0,0,w*.2);sphere([x,2.30*s+bob,z],[.06*s,.12*s,.06*s],c.dark);sphere([x,2.42*s+bob,z],[.11*s,.11*s,.11*s],c.accent);}
      if(type==='lion'){sphere([x+.63*s,1.0*s+bob,z-.28*s],[.17*s,.15*s,.16*s],[.51,.23,.13,1]);}
      if(!['beetle','frog','gecko','climber','owl'].includes(type)){
        if(state.emotion==='delighted'||state.emotion==='happy'){sphere([x,1.42*s+bob,z+.45*s],[.105*s,.065*s,.035*s],c.dark);for(const side of [-1,1])sphere([x+side*.30*s,1.52*s+bob,z+.31*s],[.09*s,.045*s,.025*s],c.accent);}
        else if(state.emotion==='concerned'){box([x,1.405*s+bob,z+.45*s],[.09*s,.012*s,.018*s],c.dark,0,0,.16);for(const side of [-1,1])sphere([x+side*.065*s,1.40*s+bob,z+.45*s],[.014*s,.018*s,.018*s],c.dark);}
        else if(state.emotion==='curious')sphere([x,1.41*s+bob,z+.45*s],[.043*s,.055*s,.032*s],c.dark);
        else {box([x,1.405*s+bob,z+.45*s],[.10*s,.014*s,.018*s],c.dark);for(const side of [-1,1])sphere([x+side*.065*s,1.40*s+bob,z+.45*s],[.014*s,.018*s,.018*s],c.dark);}
      }
      if(type==='cat'){for(const side of [-1,1])for(let j=0;j<2;j++)box([x+side*.34*s,1.53*s+bob+j*.08*s,z+.37*s],[.17*s,.012*s,.012*s],c.cream,0,0,side*.12);}
      if(type==='beetle'){sphere([x,1.38*s+bob,z-.16*s],[.35*s,.43*s,.24*s],c.dark,0,0,w*.08);sphere([x,1.4*s+bob,z+.17*s],[.31*s,.38*s,.12*s],c.accent,0,0,w*.08);box([x,1.4*s+bob,z+.275*s],[.025*s,.36*s,.012*s],[.95,.78,.37,1]);for(let side of [-1,1]){box([x+side*.22*s,1.34*s+bob,z+.27*s],[.012*s,.28*s,.012*s],[.26,.67,.56,1],0,0,side*.5);sphere([x+side*.54*s,1.0*s+bob,z+.1*s],[.14*s,.12*s,.14*s],c.accent);box([x+side*.58*s,1.10*s+bob,z+.1*s],[.12*s,.035*s,.035*s],c.dark,0,0,side*.45);}}
      if(type==='owl'){for(const side of [-1,1]){sphere([x+side*.36*s,1.15*s+bob,z+.21*s],[.18*s,.38*s,.15*s],c.coat,0,0,-side*.35);sphere([x+side*.37*s,1.12*s+bob,z+.31*s],[.09*s,.28*s,.07*s],c.cream,0,0,-side*.35);}}
      // small collar and enamel badge, authored geometry
      sphere([x,1.50*s+bob,z+.02*s],[.31*s,.075*s,.31*s],c.accent);
    }
    function drawStudioRoom(far){
      box([0,-.17,0],[5.2,.16,3.4],[.31,.49,.54,1]);
      box([0,2.05,-2.9],[5.2,2.3,.18],[.34,.43,.60,1]);box([0,4.28,-2.6],[5.2,.12,.55],[.28,.27,.49,1]);
      box([-5,2,-1.45],[.18,2.3,1.55],[.28,.31,.53,1]);box([5,2,-1.45],[.18,2.3,1.55],[.28,.31,.53,1]);
      box([-2.3,2.2,-2.68],[1.25,1.05,.07],[.18,.48,.60,1]);box([-2.3,2.2,-2.61],[1.05,.85,.035],[.94,.69,.49,1]);
      sphere([-2.67,2.72,-2.55],[.16,.16,.045],[1,.76,.40,1]);
      for(let i=0;i<8;i++){const h=.22+(i*37%5)*.10;box([-2.75+i*.13,1.50+h*.5,-2.56],[.075,h*.5,.045],i%2?[.18,.39,.50,1]:[.26,.50,.59,1]);}
      box([2.55,2,-2.64],[.35,1.45,.08],[.25,.20,.28,1]);box([1.95,3.35,-2.64],[.95,.16,.08],[.25,.20,.28,1]);
      box([2.25,1.9,-2.48],[.8,.08,.44],[.45,.26,.19,1]);
      for(let i=0;i<(far?2:5);i++)box([1.75+i*.22,2.20,-2.47],[.13,.48+(i%2)*.12,.16],i%2?[.87,.48,.24,1]:[.28,.48,.53,1],0,0,(i-2)*.06);
      box([0,.80,-1.45],[2.50,.13,.82],[.49,.25,.21,1]);box([-.1,.38,-1.40],[.12,.42,.12],[.34,.18,.16,1]);box([1.9,.40,-1.40],[.12,.44,.12],[.34,.18,.16,1]);
      box([-.42,1.50,-1.76],[.68,.48,.075],[.045,.11,.16,1]);box([-.42,1.50,-1.675],[.57,.37,.025],[.10,.58,.61,1]);
      box([-.62,1.61,-1.64],[.18,.035,.012],[.93,.77,.38,1]);box([-.39,1.44,-1.64],[.30,.025,.012],[.67,.87,.73,1]);box([-.52,1.33,-1.64],[.20,.022,.012],[.98,.55,.32,1]);
      box([1.23,1.09,-1.40],[.06,.34,.06],[.90,.59,.28,1]);sphere([1.23,1.47,-1.40],[.20,.16,.20],[.98,.70,.38,1]);
      sphere([.48,1.02,-1.22],[.19,.19,.19],[1,.78,.23,1]);sphere([.48,1.02,-1.03],[.055,.055,.055],[.99,.94,.70,1]);
      for(let i=0;i<3;i++)if(!far)box([1.4+i*.08,.93,-.94],[.43,.065,.33],[.34+i*.08,.24,.17,1],0,0,(i-1)*.035);
    }
    function drawGameStage(art,far){
      box([0,-.16,0],[7,.16,5],[...art.floor]);
      for(let band=0;band<4;band++){const t=(3-band)/3,mix=.08+.21*t,col=art.sky.map((v,i)=>i===3?v:v*(1-mix)+art.window[i]*mix);box([0,1.16+band*.86,-3.85],[7,.44,.14],col);}
      box([0,.58,-3.76],[7,.72,.12],[art.wall[0]*.83,art.wall[1]*.82,art.wall[2]*.86,1]);
      // distant horizon shelf and warm/cool planes give every stage readable depth
      box([0,.12,-3.2],[6.6,.06,.08],[art.accent[0]*.60,art.accent[1]*.60,art.accent[2]*.60,1]);
      const prop=(x,y,z,sx,sy,sz,color,rz)=>box([x,y,z],[sx,sy,sz],color,0,0,rz||0);
      const star=(x,y,z,r,color)=>sphere([x,y,z],[r,r,r],color);
      if(art.prop==='portal'){
        for(const [x,w] of [[-2.8,.52],[-2.1,.32],[2.25,.48],[2.95,.34]]){const h=1.15+(Math.abs(x)*.17);prop(x,.7+h/2,-3.6,w,h,.24,[.07,.24,.34,1]);prop(x-.06,.7+h*.78,-3.45,w*.72,.045,.025,[.28,.82,.83,1]);}
        prop(-.77,1.22,-2.65,.10,1.18,.12,art.accent);prop(.77,1.22,-2.65,.10,1.18,.12,art.accent);prop(0,1.86,-2.65,.84,.11,.12,art.accent);prop(0,.62,-2.65,1.64,.12,.6,[.10,.30,.39,1]);
        star(-1.1,2.1,-2.45,.12,[1,.82,.31,1]);star(1.1,2.05,-2.4,.09,[1,.82,.31,1]);
      } else if(art.prop==='parcel'){
        for(let i=0;i<4;i++){prop(-2.8+i*1.86,1.7,-3.65,.07,2.0,.12,[.19,.27,.29,1]);prop(-2.8+i*1.86,1.15,-3.5,.8,.07,.25,[.97,.66,.32,1]);}
        prop(-2.72,2.05,-3.47,.55,.38,.32,[.85,.51,.25,1]);prop(2.25,1.3,-3.45,.85,.44,.40,[.91,.59,.31,1]);prop(2.25,1.3,-3.20,.10,.40,.02,[1,.85,.48,1]);
        prop(0,.32,-1.8,2.7,.12,.65,[.13,.24,.27,1]);for(let i=0;i<4;i++)star(-1.2+i*.8,.45,-1.8,.07,[.28,.88,.75,1]);
      } else if(art.prop==='crystal'){
        star(-2.25,2.25,-3.3,.48,[.96,.83,.61,1]);
        prop(-2.8,.9,-3.45,.8,.12,.3,[.16,.11,.30,1]);prop(2.6,.8,-3.48,.75,.12,.3,[.16,.11,.30,1]);
        prop(0,1.18,-2.9,.12,1.1,.12,art.accent);prop(-.5,1.05,-2.9,.12,.75,.12,[.46,.34,.77,1],-.38);prop(.5,1.05,-2.9,.12,.75,.12,[.46,.34,.77,1],.38);
        star(0,1.45,-2.72,.38,[.76,.49,.96,1]);star(0,1.45,-2.38,.09,[.94,.98,1,1]);
      } else if(art.prop==='tag'){
        // stadium horizon, striped field, two target arches and lens-like tag prop
        for(let i=0;i<6;i++)prop(-2.6+i*1.04,.18,-2.9+i*.26,.82,.025,.025,i%2?[.20,.55,.52,1]:[.94,.67,.32,1],-.12);
        for(const x of [-2.7,2.7]){prop(x,1.15,-3.25,.07,1.4,.08,art.accent);prop(x+.5,1.15,-3.25,.07,1.4,.08,art.accent);prop(x+.25,1.83,-3.25,.55,.07,.08,art.accent);}
        star(-2.8,2.55,-3.2,.22,[1,.64,.31,1]);prop(2.25,1.15,-2.72,.72,.35,.34,[.12,.18,.28,1]);star(2.25,1.16,-2.5,.14,[.26,.92,.93,1]);prop(2.77,1.42,-2.65,.34,.17,.05,[1,.8,.24,1],-.16);
      } else if(art.prop==='lava'){
        // jagged volcano silhouettes and a flowing ember channel
        for(const [x,h] of [[-3,2.1],[-2.2,1.35],[-1.1,1.85],[1.1,1.4],[2.1,2.2],[3,1.55]])prop(x,.55+h*.5,-3.55,.72,h,.48,[.25,.14,.23,1],(x<0?.13:-.13));
        prop(0,.18,-2.55,5.6,.12,.5,[1,.34,.13,1]);for(let i=0;i<5;i++)star(-2+i,.36,-2.4,.10,[1,.72,.30,1]);
        for(let i=0;i<4;i++)prop(-2.6+i*1.7,.26,-1.25+i*.55,.95,.18,.68,[.18,.17,.24,1],-.08);
      } else if(art.prop==='ball'){
        for(let i=0;i<6;i++)prop(-3+i*1.2,1.55,-3.55,.8,1.1,.14,i%2?[.12,.38,.52,1]:[.16,.46,.56,1]);
        prop(0,.18,-2.15,5.4,.045,.06,[.91,.94,.82,1]);prop(0,.75,-3.3,.035,.75,.04,[.98,.84,.35,1]);
        prop(-3,1,-2.8,.09,1.35,.09,art.accent);prop(3,1,-2.8,.09,1.35,.09,art.accent);prop(0,1,-2.8,3,.06,.07,art.accent);
        const point=state.game==='G06'&&Array.isArray(state.playPoint)&&state.playPoint.length===2?state.playPoint:null;
        const bx=point?clamp(Number(point[0])||0,0,1)*5-2.5:2.4,by=point?clamp(Number(point[1])||0,0,1)*1.9+.48:1.15;
        star(bx,by,-1.8,.34,[1,.78,.18,1]);
      } else if(art.prop==='bridge'){
        prop(-3.2,1.15,-3.6,1.4,2.3,.5,[.13,.23,.36,1]);prop(3.2,1.15,-3.6,1.4,2.3,.5,[.13,.23,.36,1]);
        for(let i=0;i<7;i++){const x=-2.55+i*.84,z=-2.4-i*.24;prop(x,.36,z,.78,.14,.67,i%2?[.21,.67,.64,1]:[.35,.76,.72,1],-.04);prop(x,.64,z,.05,.54,.05,art.accent);}
        prop(-2.4,1.38,-3,.06,1.1,.06,[.33,.52,.83,1]);prop(2.4,1.38,-3,.06,1.1,.06,[.33,.52,.83,1]);
      } else {
        // theatre proscenium, curtain folds, screen and director's slate
        prop(-3,1.65,-3.6,.62,2.2,.17,[.49,.17,.29,1]);prop(3,1.65,-3.6,.62,2.2,.17,[.49,.17,.29,1]);
        for(let i=0;i<7;i++)prop(-2.45+i*.8,2.0,-3.50,.07,2.4,.07,i%2?[.54,.20,.31,1]:[.64,.24,.34,1]);
        prop(0,2.05,-3.38,2.7,.12,.18,[1,.72,.34,1]);prop(0,1.25,-3.25,1.65,.9,.12,[.07,.12,.20,1]);prop(0,1.25,-3.15,1.43,.69,.035,[.22,.63,.71,1]);
        for(let i=0;i<4;i++)prop(-1.0+i*.65,.28,-1.4,.55,.045,.65,[.58,.32,.25,1]);star(0,2.55,-2.8,.2,[1,.76,.31,1]);
      }
    }
    function splitRects(){
      const r=canvas.getBoundingClientRect(),logicalW=Math.max(1,Math.round(r.width||640)),logicalH=Math.max(1,Math.round(r.height||360));
      if(logicalW>=logicalH){const first=Math.round(Math.ceil(logicalW/2)*canvas.width/logicalW);return [{x:0,y:0,w:first,h:canvas.height},{x:first,y:0,w:canvas.width-first,h:canvas.height}];}
      const first=Math.round(Math.ceil(logicalH/2)*canvas.height/logicalH);return [{x:0,y:0,w:canvas.width,h:first},{x:0,y:first,w:canvas.width,h:canvas.height-first}];
    }
    function scene(now, eyeOffset, width, height, viewIndex){
      viewIndex=viewIndex||0;
      const pilots=Array.isArray(state.actors)&&state.actors.length?state.actors:['owl','cat','beetle'],viewActor=state.split?pilots[Math.min(viewIndex,pilots.length-1)]:state.actor,framing=state.split?'close':state.framing;
      const aspect=width/height, perspectiveM=perspective(40*PI/180,aspect,.1,60), eye=[eyeOffset+.58,3.1,8.5], vp=new Float32Array(16);
      if(state.split)eye[0]=eyeOffset;
      eye[1]=framing==='close'?2.25:framing==='medium'?2.30:3.1;
      eye[2]=framing==='close'?(state.split&&aspect>1?4.05:3.4):framing==='medium'?3.85:8.5;
      // multiply perspective × view (column-major)
      const targetY=framing==='close'?.95:framing==='medium'?1.0:1.30;
      const viewEye=lookAt(eye,[0,targetY,0],[0,1,0]);
      for(let c=0;c<4;c++)for(let r=0;r<4;r++){let v=0;for(let k=0;k<4;k++)v+=perspectiveM[k*4+r]*viewEye[c*4+k];vp[c*4+r]=v;}
      gl.uniformMatrix4fv(loc.vp,false,vp);gl.uniform3f(loc.l,-.45,-.85,-.35);gl.uniform3f(loc.fill,.65,-.22,.45);
      const far=state.detail==='far', mid=state.detail==='mid';
      const art=GAME_ART[state.game]||GAME_ART.G08;
      if(!state.actorOnly){if(state.room==='studio')drawStudioRoom(far);else drawGameStage(art,far);}
      const count=state.split||framing==='close'?1:pilots.length,selected=state.split||pilots.includes(state.actor),order=state.split||framing==='close'?[viewActor]:selected?[...pilots.filter(t=>t!==state.actor).slice(0,Math.floor((pilots.length-1)/2)),state.actor,...pilots.filter(t=>t!==state.actor).slice(Math.floor((pilots.length-1)/2))]:pilots;
      for(let i=0;i<count;i++){const spacing=count===2?1.02:1.55,x=(i-(count-1)/2)*spacing;if(state.shadows&&state.detail!=='far'&&!state.actorOnly){if(state.detail==='near'){sphere([x,.008,.48],[.57,.008,.32],[.07,.11,.14,.08]);sphere([x,.010,.48],[.42,.008,.23],[.06,.09,.12,.11]);sphere([x,.012,.48],[.27,.008,.14],[.05,.07,.09,.15]);}else sphere([x,.010,.48],[.44,.010,.24],[.07,.10,.13,.13]);}animal(order[i]||'owl',x,.48,mid?.90:far?.58:.92,i*1.7,state.split||order[i]===state.actor);}
      flush(vp);
    }
    function drawFallback(now,viewIndex,rect){
      if(!ctx2)return;
      viewIndex=viewIndex||0;rect=rect||{x:0,y:0,w:canvas.width,h:canvas.height};
      if(!state.split||viewIndex===0)ctx2.clearRect(0,0,canvas.width,canvas.height);
      ctx2.save();if(state.split){ctx2.beginPath();ctx2.rect(rect.x,rect.y,rect.w,rect.h);ctx2.clip();ctx2.translate(rect.x,rect.y);}
      const w=rect.w,h=rect.h,art=GAME_ART[state.game]||GAME_ART.G08,asRGB=c=>`rgb(${c.slice(0,3).map(v=>Math.round(v*255)).join(',')})`;
      if(!state.transparent&&!state.actorOnly){
        ctx2.fillStyle=state.room==='studio'?'#293949':asRGB(art.wall);ctx2.fillRect(0,0,w,h);ctx2.fillStyle=state.room==='studio'?'#526877':asRGB(art.floor);ctx2.fillRect(0,h*.65,w,h*.35);
        ctx2.fillStyle=state.room==='studio'?'#744737':'#a95747';ctx2.fillRect(w*.14,h*.53,w*.72,h*.07);
        if(state.room==='studio'){ctx2.fillStyle='#165563';ctx2.fillRect(w*.18,h*.22,w*.26,h*.24);ctx2.fillStyle='#f0c68b';ctx2.fillRect(w*.20,h*.24,w*.22,h*.20);ctx2.fillStyle='#193b53';ctx2.fillRect(w*.42,h*.33,w*.035,h*.19);ctx2.fillRect(w*.56,h*.26,w*.17,h*.24);ctx2.fillStyle='#2fc0bd';ctx2.fillRect(w*.575,h*.28,w*.14,h*.19);ctx2.fillStyle='#ffd36a';ctx2.beginPath();ctx2.arc(w*.78,h*.46,w*.035,0,Math.PI*2);ctx2.fill();}
        else {ctx2.fillStyle=asRGB(art.window);ctx2.fillRect(w*.09,h*.16,w*.23,h*.25);ctx2.fillStyle='#355572';for(let j=0;j<5;j++)ctx2.fillRect(w*(.11+j*.038),h*(.35-(j%2)*.06),w*.027,h*(.06+(j%2)*.06));}
      }
      if(art.prop==='ball'){
        const point=state.game==='G06'&&Array.isArray(state.playPoint)&&state.playPoint.length===2?state.playPoint:null;
        const bx=point?clamp(Number(point[0])||0,0,1)*w:w*.78,by=point?clamp(Number(point[1])||0,0,1)*h:h*.60;
        ctx2.fillStyle='#ffcf3d';ctx2.beginPath();ctx2.arc(bx,by,Math.max(5,Math.min(w,h)*.045),0,Math.PI*2);ctx2.fill();ctx2.fillStyle='#fff2a0';ctx2.beginPath();ctx2.arc(bx-Math.min(w,h)*.013,by-Math.min(w,h)*.014,Math.max(2,Math.min(w,h)*.013),0,Math.PI*2);ctx2.fill();
      }
      const all=Array.isArray(state.actors)&&state.actors.length?state.actors:[state.actor],list=state.split?[all[Math.min(viewIndex,all.length-1)]||state.actor]:state.framing==='close'?[state.actor]:all,colors={fox:'#e96a39',owl:'#98704f',beetle:'#328071',cat:'#b7a49a',otter:'#956548',lion:'#d99037',frog:'#45c99b',courier:'#9c5f38',orb:'#8058c2',gecko:'#50b56f',climber:'#6ea66b',striker:'#2995d9',striker2:'#ed6261',director:'#4d75c4',ollo:'#5fd0b1'};
      list.forEach((type,i)=>{
        const x=w*(.5+(i-(list.length-1)/2)*.20),y=h*.64+(state.reducedMotion?0:Math.sin(now*2+i)*h*.008),s=Math.min(w,h)*(state.split||state.framing==='close'?.245:state.detail==='far'?.13:.19),coat=colors[type]||colors.fox,active=state.split||type===state.actor,pose=active?state.pose:'idle';
        ctx2.save();ctx2.translate(x,y);
        if(type==='cat'||type==='fox'||type==='otter'||type==='lion'||type==='climber'){ctx2.strokeStyle=coat;ctx2.lineWidth=s*.12;ctx2.lineCap='round';ctx2.beginPath();ctx2.moveTo(s*.30,s*.22);ctx2.quadraticCurveTo(s*(.72+Math.sin(now*2+i)*.04),s*.42,s*.50,s*.65);ctx2.stroke();}
        ctx2.fillStyle='#30252a';for(const side of [-1,1]){ctx2.beginPath();ctx2.ellipse(side*s*.17,s*.64,s*.14,s*.28,side*.12,0,Math.PI*2);ctx2.fill();}
        for(const side of [-1,1]){const raised=pose==='celebrate'||((pose==='wave'||pose==='present'||pose==='reach'||pose==='mimic')&&(pose!=='mimic'||state.direction==='up'||state.direction===(side<0?'left':'right'))&&side>0);const armAngle=raised?-0.72:pose==='think'?side*.28:side*.04;ctx2.save();ctx2.translate(side*s*.38,-s*.05);ctx2.rotate(armAngle);ctx2.fillStyle=coat;ctx2.beginPath();ctx2.ellipse(0,s*.15,s*.13,s*.34,0,0,Math.PI*2);ctx2.fill();ctx2.fillStyle=type==='beetle'?'#edaa47':'#fff0d8';ctx2.beginPath();ctx2.arc(0,s*.43,s*.10,0,Math.PI*2);ctx2.fill();ctx2.restore();}
        if(type==='lion'){ctx2.fillStyle='#a84424';ctx2.beginPath();ctx2.arc(0,-s*.72,s*.52,0,Math.PI*2);ctx2.fill();for(let k=0;k<8;k++){const a=k*Math.PI/4;ctx2.beginPath();ctx2.arc(Math.cos(a)*s*.45,-s*.72+Math.sin(a)*s*.45,s*.16,0,Math.PI*2);ctx2.fill();}}
      if(type==='courier'){ctx2.fillStyle='#10a99f';ctx2.fillRect(-s*.45,-s*.15,s*.24,s*.42);ctx2.beginPath();ctx2.ellipse(0,-s*1.04,s*.42,s*.16,0,0,Math.PI*2);ctx2.fill();}
      if(type==='director'){ctx2.fillStyle='#18213e';ctx2.fillRect(-s*.42,-s*.12,s*.25,s*.46);ctx2.fillRect(-s*.35,-s*1.05,s*.7,s*.12);}
      if(type==='ollo'){ctx2.fillStyle='#5fd0b1';ctx2.beginPath();ctx2.ellipse(0,s*.04,s*.20,s*.43,.1,0,Math.PI*2);ctx2.fill();ctx2.strokeStyle='#193945';ctx2.lineWidth=s*.035;ctx2.beginPath();ctx2.moveTo(0,-s*1.05);ctx2.lineTo(0,-s*1.32);ctx2.stroke();ctx2.beginPath();ctx2.arc(0,-s*1.37,s*.07,0,Math.PI*2);ctx2.fill();}
        ctx2.fillStyle=coat;ctx2.beginPath();ctx2.ellipse(0,0,s*.46,s*.62,0,0,Math.PI*2);ctx2.fill();
        if(type==='beetle'){ctx2.fillStyle='#153f3d';ctx2.beginPath();ctx2.ellipse(0,0,s*.38,s*.48,0,0,Math.PI*2);ctx2.fill();for(const side of [-1,1]){ctx2.strokeStyle='#183e3b';ctx2.lineWidth=s*.05;ctx2.beginPath();ctx2.moveTo(side*s*.16,-s*.78);ctx2.quadraticCurveTo(side*s*.42,-s*1.26,side*s*.27,-s*1.4);ctx2.stroke();}}
        ctx2.fillStyle=type==='owl'?'#f6cf80':'#fff0d8';ctx2.beginPath();ctx2.ellipse(0,-s*.67,s*.38,s*.34,0,0,Math.PI*2);ctx2.fill();
        if(type==='owl'){ctx2.fillStyle=coat;ctx2.beginPath();ctx2.moveTo(-s*.34,-s*.98);ctx2.lineTo(-s*.19,-s*1.34);ctx2.lineTo(-s*.05,-s*.94);ctx2.moveTo(s*.34,-s*.98);ctx2.lineTo(s*.19,-s*1.34);ctx2.lineTo(s*.05,-s*.94);ctx2.fill();}
        if(type==='cat'||type==='fox'){ctx2.beginPath();ctx2.moveTo(-s*.36,-s*.86);ctx2.lineTo(-s*.3,-s*1.3);ctx2.lineTo(-s*.04,-s*.95);ctx2.moveTo(s*.36,-s*.86);ctx2.lineTo(s*.3,-s*1.3);ctx2.lineTo(s*.04,-s*.95);ctx2.fill();}
        for(const side of [-1,1]){ctx2.fillStyle=type==='owl'?'#e5a941':'#fff';ctx2.beginPath();ctx2.arc(side*s*.16,-s*.70,s*.13,0,Math.PI*2);ctx2.fill();ctx2.fillStyle='#132b38';ctx2.beginPath();ctx2.arc(side*s*.16,-s*.70,s*.074,0,Math.PI*2);ctx2.fill();ctx2.fillStyle='#fff';ctx2.beginPath();ctx2.arc(side*s*.13,-s*.735,s*.028,0,Math.PI*2);ctx2.fill();}
        if(type==='owl'){ctx2.fillStyle='#f4ac38';ctx2.beginPath();ctx2.moveTo(-s*.10,-s*.51);ctx2.lineTo(s*.10,-s*.51);ctx2.lineTo(0,-s*.32);ctx2.fill();}
        else if(type==='frog'){ctx2.fillStyle='#f2c345';ctx2.beginPath();ctx2.ellipse(0,-s*.47,s*.20,s*.13,0,0,Math.PI*2);ctx2.fill();}
        else{ctx2.fillStyle='#402a27';ctx2.beginPath();ctx2.arc(0,-s*.47,s*.05,0,Math.PI*2);ctx2.fill();ctx2.strokeStyle='#402a27';ctx2.lineWidth=s*.025;ctx2.beginPath();ctx2.moveTo(0,-s*.44);ctx2.quadraticCurveTo(0,-s*.34,s*.09,-s*.39);ctx2.stroke();}
        if(type==='cat'){ctx2.strokeStyle='#fff1da';ctx2.lineWidth=Math.max(1,s*.022);for(const side of [-1,1])for(let j=0;j<2;j++){ctx2.beginPath();ctx2.moveTo(side*s*.27,-s*.45);ctx2.lineTo(side*s*.56,-s*(.38+j*.08));ctx2.stroke();}}
        ctx2.fillStyle=asRGB(art.accent);ctx2.fillRect(-s*.28,s*.17,s*.56,s*.08);ctx2.restore();
      });
      ctx2.restore();
    }
    function resize(){dpr=clamp(root.devicePixelRatio||1,1,2);const r=canvas.getBoundingClientRect();const w=Math.max(1,Math.round((r.width||640)*dpr)),h=Math.max(1,Math.round((r.height||360)*dpr));if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h;}if(fallbackCanvas){fallbackCanvas.width=w;fallbackCanvas.height=h;fallbackCanvas.style.left=`${r.left}px`;fallbackCanvas.style.top=`${r.top}px`;fallbackCanvas.style.width=`${r.width}px`;fallbackCanvas.style.height=`${r.height}px`;}}
    function render(ts){raf=0;if(!alive||!state.visible)return;resize();const now=state.manualTime!==null?state.manualTime:state.reducedMotion?0:state.paused?frozenTime:ts/1000;time=now;triangles=0;calls=0;if(gl&&!failed){gl.viewport(0,0,canvas.width,canvas.height);gl.clearColor(state.transparent?.08:.12,state.transparent?.14:.22,state.transparent?.18:.31,state.transparent?0:1);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);if(state.split){gl.enable(gl.SCISSOR_TEST);const rects=splitRects();for(let side=0;side<2;side++){const r=rects[side],glY=canvas.height-r.y-r.h;gl.viewport(r.x,glY,r.w,r.h);gl.scissor(r.x,glY,r.w,r.h);scene(now,side?1.0:-1.0,r.w,r.h,side);}gl.disable(gl.SCISSOR_TEST);}else scene(now,0,canvas.width,canvas.height);}else if(state.split){const rects=splitRects();for(let side=0;side<2;side++)drawFallback(now,side,rects[side]);}else drawFallback(now);renderN++;if(last){const dt=ts-last;frameSum+=dt;frameMax=Math.max(frameMax,dt);frameN++;frameDeltas.push(dt);if(frameDeltas.length>360)frameDeltas.shift();}last=ts;if(state.visible&&!state.paused&&!state.reducedMotion&&state.manualTime===null)raf=root.requestAnimationFrame(render);}
    function schedule(){if(alive&&state.visible&&!raf)raf=root.requestAnimationFrame(render);}
    function setVisible(value,fromDocument){const requested=!!value;if(!fromDocument)manuallyHidden=!requested;const visible=requested&&!manuallyHidden&&(!root.document||!root.document.hidden);if(state.visible&&!visible)frozenTime=time;state.visible=visible;if(!visible&&raf){root.cancelAnimationFrame(raf);raf=0;}else if(visible)schedule();}
    if(typeof ResizeObserver!=='undefined'){observer=new ResizeObserver(()=>{resize();schedule();});observer.observe(canvas);} resize();schedule();
    const percentile=q=>{const a=frameDeltas.slice().sort((x,y)=>x-y);return a.length?a[Math.min(a.length-1,Math.ceil(q*a.length)-1)]:0;};
    const api={set(patch){
      if(!alive||!patch)return api;
      patch=Object.assign({},patch);
      if(patch.playPoint!==undefined){const p=patch.playPoint;patch.playPoint=Array.isArray(p)&&p.length===2&&Number.isFinite(Number(p[0]))&&Number.isFinite(Number(p[1]))?[clamp(Number(p[0]),0,1),clamp(Number(p[1]),0,1)]:null;}
      if(patch.game&&patch.game!=='G06'&&patch.playPoint===undefined)patch.playPoint=null;
      if(patch.pair&&!patch.actors)patch.actors=patch.pair;
      if(patch.room)customRoom=true;
      if(patch.time!==undefined&&patch.manualTime===undefined)patch.manualTime=patch.time;
      if(patch.timeSeconds!==undefined&&patch.manualTime===undefined)patch.manualTime=patch.timeSeconds;
      if(patch.mood!==undefined&&patch.emotion===undefined)patch.emotion=patch.mood;
      if(patch.action){const art=GAME_ART[patch.game||state.game]||GAME_ART.G08, reaction=art.reaction[patch.action];if(reaction){if(patch.pose===undefined)patch.pose=reaction[0];if(patch.emotion===undefined)patch.emotion=reaction[1];}}
      if(patch.actors)customRoster=true;
      if(patch.game&&!customRoster&&!customActor){const art=GAME_ART[patch.game]||GAME_ART.G08;state.actor=art.actor;state.actors=art.actors;}
      if(patch.game&&!customRoom)state.room='game';
      if(patch.actorOnly&&!('transparent'in patch))state.transparent=true;
      if(patch.paused!==undefined&&patch.paused&&!state.paused)frozenTime=time;
      if(patch.visible!==undefined)setVisible(patch.visible);
      Object.assign(state,patch);
      if(patch.visible!==undefined)state.visible=!manuallyHidden&&!!patch.visible&&(!root.document||!root.document.hidden);
      if(patch.detail&&patch.shadows===undefined)state.shadows=state.detail!=='far';
      if(patch.manualTime!==undefined)state.manualTime=patch.manualTime;
      if(patch.detail&&gl){gl.deleteBuffer(meshes.ball.pb);gl.deleteBuffer(meshes.ball.nb);gl.deleteBuffer(meshes.ball.ib);meshes.ball=geometry(gl,'ball',state.detail==='far'?3:state.detail==='mid'?5:8);}
      schedule();return api;
    },update(patch){if(typeof patch==='number')return api.set({manualTime:patch});if(patch)return api.set(patch);return api;},pause(){return api.set({paused:true});},resume(){state.manualTime=null;state.paused=false;schedule();return api;},setVisible,show(){return setVisible(true),api;},hide(){return setVisible(false),api;},resetStats(){frameN=0;renderN=0;frameSum=0;frameMax=0;frameDeltas=[];last=0;return api;},destroy(){if(!alive)return;alive=false;if(raf)root.cancelAnimationFrame(raf);if(observer)observer.disconnect();canvas.removeEventListener('webglcontextlost',onContextLost);if(root.document)root.document.removeEventListener('visibilitychange',onDocumentVisibility);if(fallbackCanvas)fallbackCanvas.remove();if(gl&&!failed){Object.values(meshes).forEach(g=>[g.pb,g.nb,g.ib].forEach(b=>gl.deleteBuffer(b)));gl.deleteBuffer(batchBuffer);gl.deleteProgram(program);}return null;},stats(){const meshList=Object.values(meshes),gpuMeshBytes=meshList.reduce((sum,g)=>sum+g.positions.length*4+g.normals.length*4+g.indices.length*2,0),cpuMeshBytesEstimate=meshList.reduce((sum,g)=>sum+(g.positions.length+g.normals.length+g.indices.length)*8,0),cpuBatchStagingBytesEstimate=batchBytes*3,gpuBufferPayloadBytes=gpuMeshBytes+batchBytes;return {renderer:failed?'2d-fallback':'webgl1',game:state.game,room:state.room,actor:state.actor,actors:state.actors,pose:state.pose,emotion:state.emotion,time:time,detail:state.detail,trianglesPerFrame:triangles,drawCallsPerFrame:calls,drawPrograms:failed?0:1,colorVariants:Object.keys(PALETTE).length,sampledTextureBytes:0,batchBufferBytes:batchBytes,gpuBufferPayloadBytes,gpuBufferBytes:gpuBufferPayloadBytes,cpuGeometryBytesEstimate:cpuMeshBytesEstimate,cpuBatchStagingBytesEstimate,geometryBytesEstimate:gpuBufferPayloadBytes+cpuMeshBytesEstimate+cpuBatchStagingBytesEstimate,renderedFrames:renderN,frameIntervals:frameN,frameMeanMs:frameN?frameSum/frameN:0,frameP50Ms:percentile(.5),frameP95Ms:percentile(.95),frameP99Ms:percentile(.99),frameMaxMs:frameMax,elapsedMs:(typeof performance!=='undefined'?performance.now():Date.now())-started,canvas:[canvas.width,canvas.height],transparent:state.transparent,actorOnly:state.actorOnly,split:state.split,viewRects:state.split?splitRects():[{x:0,y:0,w:canvas.width,h:canvas.height}],shadows:state.shadows&&state.detail!=='far',playPoint:state.playPoint,manuallyHidden,visible:state.visible,paused:state.paused||state.reducedMotion||!state.visible};}};
    return api;
  }
  root.WCStudio={mount};
})(typeof window!=='undefined'?window:globalThis);
