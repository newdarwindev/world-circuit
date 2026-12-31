/* Deterministic, articulated animal rigs for the procedural studio renderer. */
(function (root) {
  'use strict';

  const TAU = Math.PI * 2;
  const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, Number(v) || 0));
  const mix = (a, b, t) => a + (b - a) * t;
  const mod = (v, n) => ((v % n) + n) % n;
  const smooth = t => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };
  const TYPES = ['fox','owl','beetle','otter','cat','lion','frog','courier','orb',
    'gecko','climber','striker','striker2','director','ollo'];
  const POSES = ['idle','wave','reach','present','celebrate','think','mimic'];
  const EMOTIONS = ['neutral','focused','delighted','concerned','curious','calm','surprised'];

  const SPECIES = {
    fox:{ears:'point',muzzle:'fox',tail:'bush',feet:'paw',shape:'slim',accent:'tail'},
    owl:{ears:'tuft',muzzle:'beak',tail:'none',feet:'talon',shape:'round',accent:'wing'},
    beetle:{ears:'antenna',muzzle:'mandible',tail:'none',feet:'claw',shape:'shell',accent:'shell'},
    otter:{ears:'round',muzzle:'whisker',tail:'flat',feet:'paw',shape:'long',accent:'scarf'},
    cat:{ears:'point',muzzle:'cat',tail:'curl',feet:'paw',shape:'slim',accent:'whisker'},
    lion:{ears:'round',muzzle:'cat',tail:'tuft',feet:'paw',shape:'broad',accent:'mane'},
    frog:{ears:'none',muzzle:'frog',tail:'none',feet:'web',shape:'low',accent:'eye'},
    courier:{ears:'round',muzzle:'bear',tail:'none',feet:'boot',shape:'round',accent:'satchel'},
    orb:{ears:'fin',muzzle:'orb',tail:'float',feet:'stub',shape:'orb',accent:'antenna'},
    gecko:{ears:'none',muzzle:'gecko',tail:'curl',feet:'suction',shape:'long',accent:'stripe'},
    climber:{ears:'point',muzzle:'goat',tail:'stub',feet:'claw',shape:'compact',accent:'harness'},
    striker:{ears:'point',muzzle:'raccoon',tail:'ring',feet:'boot',shape:'athletic',accent:'jersey'},
    striker2:{ears:'round',muzzle:'fox',tail:'none',feet:'boot',shape:'athletic',accent:'jersey'},
    director:{ears:'tuft',muzzle:'beak',tail:'none',feet:'talon',shape:'slim',accent:'slate'},
    ollo:{ears:'round',muzzle:'owl',tail:'none',feet:'paw',shape:'round',accent:'crest'}
  };

  const POSE = {
    idle:{arms:[-.18,.18],elbows:[-.08,.08],lean:0,head:0,knee:0,root:0},
    wave:{arms:[-.22,2.86],elbows:[-.12,.48],lean:-.04,head:.06,knee:.04,root:0},
    reach:{arms:[-.10,1.16],elbows:[.22,-.12],lean:-.10,head:.08,knee:.02,root:0},
    present:{arms:[-.30,1.38],elbows:[-.12,.26],lean:-.05,head:.03,knee:.03,root:0},
    celebrate:{arms:[-2.32,2.32],elbows:[-.28,.28],lean:-.03,head:-.08,knee:-.10,root:.04},
    think:{arms:[1.90,.16],elbows:[.34,-.05],lean:.08,head:-.12,knee:0,root:0},
    mimic:{arms:[-.9,.9],elbows:[.22,-.22],lean:0,head:0,knee:0,root:0}
  };

  function poseControls(pose, direction, emotion, t, still, type) {
    const p = POSE[pose] || POSE.idle;
    const d = direction === 'left' ? -1 : direction === 'right' ? 1 : 0;
    const lookY = direction === 'up' ? .12 : direction === 'down' ? -.10 : 0;
    const beat = still ? 0 : Math.sin(t * 2.4) * .045;
    const flick = still ? 0 : Math.sin(t * 4.2 + .7) * .09;
    let a0=p.arms[0], a1=p.arms[1], e0=p.elbows[0], e1=p.elbows[1];
    if (pose === 'mimic') { a0 = -.2 - d*.62; a1 = .2 + d*.62; e0 = -d*.2; e1 = d*.2; }
    if (pose === 'wave') a1 += flick;
    if (pose === 'celebrate' && !still) { a0 -= flick*.45; a1 += flick*.45; }
    if (pose === 'idle') { a0 -= beat; a1 += beat; }
    const face = {
      neutral:{eye:1,brow:0,mouth:0,cheek:0},
      focused:{eye:.91,brow:-.17,mouth:-.12,cheek:0},
      delighted:{eye:1.03,brow:.10,mouth:1,cheek:.65},
      concerned:{eye:.91,brow:.24,mouth:-1,cheek:0},
      curious:{eye:1.08,brow:.13,mouth:.24,cheek:.15},
      calm:{eye:.88,brow:0,mouth:.12,cheek:0},
      surprised:{eye:1.18,brow:.29,mouth:.65,cheek:0}
    }[emotion] || {eye:1,brow:0,mouth:0,cheek:0};
    if (emotion === 'delighted' && !still) face.mouth += Math.sin(t*2)*.07;
    const blinkAt = mod(t + (Number(type.length)||0)*.173, 4.7);
    const blink = !still && blinkAt > 3.88 && blinkAt < 4.06 ? .12 + .88*smooth(Math.abs(blinkAt-3.97)/.09) : 1;
    return {arms:[clamp(a0,-2.65,2.65),clamp(a1,-2.65,2.65)],
      elbows:[clamp(e0,-.55,.55),clamp(e1,-.55,.55)],lean:p.lean,head:p.head+lookY*.6,
      knee:p.knee,root:p.root,bob:still?0:(Math.sin(t*2.2)*.028),tail:still?0:Math.sin(t*2.1+.8)*.15,
      wing:still?0:Math.sin(t*3.3)*.14,gaze:[d*.105,lookY],eyeOpen:face.eye*blink,
      brow:face.brow,mouth:face.mouth,cheek:face.cheek,pose,emotion,direction};
  }

  function sample(options) {
    options=options||{};
    const type=TYPES.includes(options.type)?options.type:'fox';
    const pose=POSE[options.pose]?options.pose:'idle';
    const emotion=EMOTIONS.includes(options.emotion)?options.emotion:'neutral';
    const direction=['left','right','up','down'].includes(options.direction)?options.direction:'up';
    const still=options.reducedMotion===true;
    const now=Number.isFinite(options.now)?options.now:0;
    const phase=Number.isFinite(options.phase)?options.phase:0;
    const next=poseControls(pose,direction,emotion,now+phase,still,type);
    const motion=options.motion;
    if (!motion || !Number.isFinite(motion.blend)) return next;
    const fromPose=POSE[motion.fromPose]?motion.fromPose:'idle';
    const fromEmotion=EMOTIONS.includes(motion.fromEmotion)?motion.fromEmotion:'neutral';
    const fromDirection=['left','right','up','down'].includes(motion.fromDirection)?motion.fromDirection:'up';
    const previous=poseControls(fromPose,fromDirection,fromEmotion,now+phase,still,type);
    const w=clamp(motion.blend,0,1);
    const out={...next};
    for(const k of ['lean','head','knee','root','bob','tail','wing','eyeOpen','brow','mouth','cheek'])
      out[k]=mix(previous[k],next[k],w);
    for(const k of ['arms','elbows','gaze']) out[k]=next[k].map((v,i)=>mix(previous[k][i],v,w));
    out.transition=w; return out;
  }

  function draw(input) {
    const {sphere,box,palette,type:rawType,x=0,z=0,s=1,phase=0,now=0,active=false,state={}}=input||{};
    if (typeof sphere!=='function'||typeof box!=='function') return {parts:0,error:'draw callbacks required'};
    const type=TYPES.includes(rawType)?rawType:'fox';
    const colors=palette||{};
    const c=colors[type]||colors.fox||{};
    const coat=c.coat||[.75,.40,.25,1], cream=c.cream||[.96,.82,.65,1], dark=c.dark||[.20,.16,.17,1],
      accent=c.accent||[.95,.65,.24,1], eye=c.eye||[.08,.12,.16,1];
    const detail=state.detail||'near', far=detail==='far', mid=detail==='mid', reduced=state.reducedMotion===true;
    const pose=active?(state.pose||'idle'):type==='cat'?'think':type==='beetle'?'present':'idle';
    const q=sample({type,pose,emotion:state.emotion||'neutral',direction:state.direction||'up',
      phase,now,reducedMotion:reduced,motion:active?state.motion:null});
    let count=0;
    const sp=(p,sc,col,ry=0,rx=0,rz=0)=>{sphere([x+p[0]*s,p[1]*s,z+p[2]*s],sc.map(v=>v*s),col,ry,rx,rz);count++;};
    const bx=(p,sc,col,rz=0)=>{box([x+p[0]*s,p[1]*s,z+p[2]*s],sc.map(v=>v*s),col,0,0,rz);count++;};
    const seg=(a,b,r,col,depth=.12)=>{
      const dx=b[0]-a[0],dy=b[1]-a[1],dz=b[2]-a[2],len=Math.hypot(dx,dy,dz)||.001;
      sp([(a[0]+b[0])/2,(a[1]+b[1])/2,(a[2]+b[2])/2],[r,len*.58,depth],col,0,0,-Math.atan2(dx,dy));
      sp(b,[r*1.08,r*1.08,r*1.08],col);
    };
    const bob=q.bob;
    // Tail chain is behind the torso, with an independently posed tip.
    const tailType=SPECIES[type].tail;
    const tailColor=type==='fox'?cream:type==='cat'||type==='otter'?dark:accent;
    if (!far && tailType!=='none') {
      const sw=q.tail+(pose==='celebrate'?.16:0), base=[-.27,1.02+bob,-.18], mid=[-.55+sw*.25,.88+bob+sw*.25,-.27], tip=[-.77+sw*.65,.97+bob+sw*.38,-.30];
      seg(base,mid,type==='fox'?.16:.085,coat,.12); seg(mid,tip,type==='fox'?.20:.065,tailColor,.12);
      if(tailType==='tuft') sp(tip,[.14,.13,.14],accent);
      if(tailType==='ring') bx(tip,[.15,.075,.12],cream,-.2);
    }
    // Feet, articulated knees and planted toe pads. Both soles stay at y=.11s.
    const legY=.55+bob+q.knee*.10;
    for(let side of [-1,1]){
      const hip=[side*.22,legY+.11,.015], knee=[side*(.23+q.knee*.06),.34+bob,.05], ankle=[side*.24,.16, .09];
      if(detail==='near'){seg(hip,knee,.095,coat,.15);seg(knee,ankle,.072,coat,.13);}
      else seg(hip,ankle,.082,coat,.13);
      const foot=[side*.25,.105,.18];
      sp(foot,type==='frog'?[.18,.085,.23]:[.14,.09,.22],type==='striker'||type==='striker2'?dark:coat);
      if(!far&&!mid&&(type==='frog'||type==='gecko')) for(let toe=-1;toe<=1;toe++) sp([foot[0]+toe*.085,.07,.32],[.042,.045,.105],accent);
      else if(!far&&type==='owl') bx([foot[0],.055,.30],[.17,.055,.18],accent);
    }
    // Torso and neck pivot.
    const torsoW=SPECIES[type].shape==='broad'?.50:SPECIES[type].shape==='slim'?.34:SPECIES[type].shape==='athletic'?.40:.42;
    if(type==='orb'){
      sp([0,1.12+bob,.0],[.49,.49,.38],coat,0,0,q.lean);
      sp([0,.98+bob,.29],[.29,.24,.09],cream);
      for(let side of [-1,1]) sp([side*.44,1.14+bob,-.02],[.15,.26,.12],accent,0,0,side*(.24+q.wing));
    } else {
      sp([0,1.05+bob,.0],[torsoW,.55,.29],coat,0,0,q.lean);
      sp([0,.92+bob,.245],[torsoW*.57,.31,.07],cream);
    }
    if(type==='striker'||type==='striker2'){
      bx([0,1.05+bob,.292],[.075,.43,.025],accent,q.lean);
      bx([0,1.35+bob,.28],[.40,.055,.03],cream);
    }
    if(type==='courier'){
      sp([-.33,1.12+bob,-.14],[.20,.24,.15],[.50,.26,.12,1],0,0,-.18);
      bx([-.33,1.12+bob,.0],[.21,.19,.035],accent,-.18);
    }
    if(type==='climber'){
      bx([0,1.00+bob,.31],[.15,.47,.045],accent,q.lean);
      for(let side of [-1,1]) bx([side*.20,1.21+bob,.27],[.08,.26,.03],dark,side*.25);
    }
    if(type==='owl'||type==='director'||type==='ollo'){
      // Folded wing feathers are a compact silhouette cue at mid and far LOD.
      for(let side of [-1,1]){
        const flap=q.wing*(active?1:.25), ang=side*(.18+flap);
        sp([side*.38,1.20+bob,.32],[.18,.35,.12],type==='ollo'?accent:coat,0,0,ang);
        if(detail==='near') for(let j=0;j<2;j++) sp([side*(.48+j*.035),1.03+j*.12+bob,.41],[.07,.15,.075],cream,0,0,ang);
      }
    }
    if(type==='beetle'){
      sp([0,1.13+bob,-.22],[.43,.43,.32],dark,0,0,q.lean);
      sp([0,1.15+bob,.12],[.37,.39,.22],accent,0,0,q.lean);
      bx([0,1.15+bob,.34],[.035,.36,.025],cream);
      if(detail==='near') for(let side of [-1,1]) for(let j=0;j<2;j++) bx([side*(.36+j*.06),1.0+j*.18+bob,.08],[.02,.16,.02],cream,side*.45);
    }
    // Shoulder → elbow → wrist chains. The right/front hand owns the active prop.
    const shoulders=[[-.34,1.42+bob,.34],[.34,1.42+bob,.36]], wrists=[];
    for(let i=0;i<2;i++){
      const side=i===0?-1:1, angle=q.arms[i], elbowA=angle+q.elbows[i];
      const upper=.31, lower=.29;
      const elbow=[shoulders[i][0]+Math.sin(angle)*upper,shoulders[i][1]-Math.cos(angle)*upper,shoulders[i][2]+.035];
      const wrist=[elbow[0]+Math.sin(elbowA)*lower,elbow[1]-Math.cos(elbowA)*lower,elbow[2]+.025];
      wrists.push(wrist);
      const sleeve=type==='striker'||type==='striker2'?accent:coat;
      if(detail==='near'){seg(shoulders[i],elbow,.09,sleeve,.13);seg(elbow,wrist,.066,cream,.105);}
      else seg(shoulders[i],wrist,.078,sleeve,.12);
      sp(wrist,[.10,.09,.09],type==='frog'?accent:cream);
      if(type==='owl'||type==='director'||type==='ollo'){
        if(detail==='near') for(let feather=0;feather<2;feather++) sp([wrist[0]+side*(.045+feather*.045),wrist[1]-.06-feather*.07,wrist[2]-.025],[.055,.11,.055],accent,0,0,side*.25);
      } else if(type==='frog'&&detail==='near') for(let finger=-1;finger<=1;finger++) sp([wrist[0]+finger*.055,wrist[1]-.025,wrist[2]+.025],[.028,.048,.045],accent);
    }
    // Head is a neck joint, not a rigid sticker. Body lean and attentive gaze remain visible.
    const headY=2.00+bob+q.head;
    const headW=type==='orb'?.46:type==='frog'?.42:type==='owl'||type==='ollo'?.43:type==='beetle'?.38:.39;
    const headH=type==='orb'?.43:type==='owl'||type==='ollo'?.38:.35;
    sp([0,1.70+bob,.27],[.14,.19,.11],coat,0,0,q.head);
    sp([0,1.54+bob,.32],[.25,.065,.055],accent,0,0,q.head);
    sp([0,headY,.045],[headW,headH,.32],type==='lion'?cream:coat,0,0,q.head);
    if(type==='lion'){
      sp([0,headY-.02,-.10],[.57,.51,.42],[.50,.23,.13,1]);
      for(let k=0;k<6;k++){const a=k*Math.PI/3;sp([Math.cos(a)*.43,headY+Math.sin(a)*.32,-.07],[.16,.19,.15],[.66,.31,.15,1]);}
    }
    // Species-specific ear, crest, horn or antenna silhouettes.
    if(!far){
      if(['point','tuft','round'].includes(SPECIES[type].ears)) for(let side of [-1,1]){
        const ex=side*(headW*.72), ey=headY+(type==='owl'||type==='director'?.27:.24);
        const earShape=SPECIES[type].ears==='round';
        sp([ex,ey,.0],earShape?[.14,.14,.12]:[.12,.22,.09],type==='lion'?cream:coat,0,0,-side*.22);
        if(detail==='near'){
          if(earShape) sp([ex,ey+.005,.088],[.073,.08,.026],accent);
          else sp([ex,ey-.015,.085],[.06,.12,.025],accent,0,0,-side*.22);
        }
      }
      if(SPECIES[type].ears==='antenna') for(let side of [-1,1]){
        const end=[side*.16,headY+.42,.04]; seg([side*.12,headY+.22,.0],end,.025,dark,.035);sp(end,[.055,.055,.055],accent);
      }
      if(type==='climber') for(let side of [-1,1]) sp([side*.25,headY+.34,0],[.10,.25,.08],dark,0,0,-side*.22);
      if(type==='frog') for(let side of [-1,1]) sp([side*.25,headY+.21,.15],[.15,.16,.14],coat);
      if(type==='orb') for(let side of [-1,1]) sp([side*.40,headY-.02,.0],[.19,.12,.07],accent,0,0,side*.35);
    }
    // Face plane: deep-set eye socket, sclera, iris, highlight, brow and expressive jaw.
    const eyeSpread=type==='frog'||type==='owl'||type==='ollo'?.23:.17;
    if(type==='owl'||type==='director'||type==='ollo')
      sp([0,headY+.015,.328],[.31,.245,.035],type==='ollo'?cream:cream,0,0,q.head);
    for(let side of [-1,1]){
      const ex=side*eyeSpread, ey=headY+(type==='frog'||type==='owl'||type==='ollo'?.035:.055);
      const open=Math.max(.075,.13*q.eyeOpen);
      sp([ex,ey,.326],[.105,.13,.045],type==='owl'||type==='ollo'?accent:dark);
      sp([ex,ey,.361],[.077,open,.031],cream);
      const gazeX=q.gaze[0]*.48;
      sp([ex+gazeX,ey+q.gaze[1]*.32,.390],[.041,.060*q.eyeOpen,.021],eye);
      if(detail==='near') sp([ex+gazeX-.013,ey+.024,.410],[.015,.019,.012],[1,1,1,1]);
      if(detail==='near') bx([ex,ey+.17+q.brow*.13,.34],[.11,.027,.025],dark,side*q.brow*.34);
    }
    // Muzzle and nose distinguish mammal, amphibian and bird profiles.
    const muzzle=SPECIES[type].muzzle;
    if(muzzle==='beak'){
      sp([0,headY-.11,.39],[.11,.10,.14],accent);
      sp([0,headY-.19,.40],[.065,.07,.12],dark,0,0,.15);
    } else if(muzzle==='frog'){
      sp([0,headY-.12,.355],[.28,.13,.10],cream);
    } else if(muzzle==='mandible'){
      bx([0,headY-.20,.37],[.18,.055,.06],dark);
    } else if(muzzle==='orb'){
      sp([0,headY-.12,.365],[.13,.075,.06],accent);
    } else {
      const wide=muzzle==='fox'||muzzle==='bear'||muzzle==='whisker'?.19:.15;
      sp([0,headY-.13,.36],[wide,.12,.12],cream);
      if(!far) sp([0,headY-.10,.46],[.055,.044,.038],dark);
      if(detail==='near'&&(muzzle==='whisker'||muzzle==='cat')) for(let side of [-1,1]){
        if(!far){
          bx([side*.28,headY-.13,.395],[.18,.012,.014],cream,side*.08);
          sp([side*.19,headY-.11,.445],[.018,.018,.014],dark);
        }
      }
    }
    if(type==='striker'){
      sp([-.18,headY+.02,.32],[.11,.17,.035],dark);
      sp([.18,headY+.02,.32],[.11,.17,.035],dark);
    }
    if(type==='courier'&&!far){
      // Round glasses bridge the eye sockets and stay on the head joint.
      for(let side of [-1,1]){
        const ex=side*.17;
        bx([ex,headY+.055,.414],[.12,.11,.025],accent);
      }
      bx([0,headY+.055,.42],[.08,.022,.02],accent);
    }
    const mouthY=headY-.265;
    if(q.mouth>0.48) sp([0,mouthY,.383],[.11,.075,.035],dark);
    else bx([0,mouthY,.385],[.115,.016,.025],dark,q.mouth<-.5?.16:0);
    if(q.cheek>.25&&detail==='near') for(let side of [-1,1]) sp([side*.28,headY-.16,.355],[.065,.035,.02],accent);
    if(type==='fox'&&!far) for(let side of [-1,1]) sp([side*.095,headY-.17,.46],[.08,.07,.07],cream);
    if(type==='otter'&&detail==='near') for(let side of [-1,1]) for(let j=0;j<2;j++) bx([side*.32,headY-.14-j*.05,.39],[.10,.008,.01],dark,side*.07);

    // Hand-attached signature objects. Coordinates derive from the wrist chain.
    const hand=wrists[1], game=state.game||'';
    const propColor=game==='G03'?[.74,.47,.98,1]:game==='G06'?[1,.74,.20,1]:game==='G08'?accent:accent;
    if(active && ['present','reach','wave','celebrate'].includes(pose) && detail==='near'){
      const at=[hand[0]+.045,hand[1]-.015,hand[2]+.12];
      if(type==='courier'||game==='G02'){
        bx(at,[.18,.16,.13],propColor);bx([at[0],at[1],at[2]+.075],[.028,.16,.018],cream);
      } else if(type==='director'||game==='G08'){
        bx(at,[.19,.14,.035],dark,-.12);bx([at[0],at[1],at[2]+.026],[.15,.10,.012],accent,-.12);
      } else if(type==='striker'||type==='striker2'||game==='G06') sp(at,[.12,.12,.12],propColor);
      else if(type==='owl'||type==='ollo'||game==='G04'){
        bx(at,[.045,.25,.05],propColor,-.24);sp([at[0],at[1]+.15,at[2]],[.09,.09,.06],cream);
      } else if(game==='G03'){
        sp(at,[.095,.16,.09],propColor,0,0,.16);sp([at[0],at[1]+.16,at[2]],[.045,.045,.045],cream);
      } else {
        bx(at,[.12,.10,.06],propColor,.12);
      }
    }
    return {parts:count,type,pose:q.pose,emotion:q.emotion,hand:[x+hand[0]*s,hand[1]*s,z+hand[2]*s]};
  }

  root.WCRig=Object.freeze({version:'rig-v1',types:Object.freeze(TYPES),poses:Object.freeze(POSES),
    emotions:Object.freeze(EMOTIONS),sample,draw});
})(typeof globalThis!=='undefined'?globalThis:this);
