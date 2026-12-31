/* World-space display and offscreen director camera. The display has no input
   plane of its own. Hit testing uses the exact vertices submitted this frame. */
(function(root){
  'use strict';
  function layout(aspect,zoom,index=0,split=false){
    const tall=aspect<1.48, f=Math.tan(Math.PI/9);
    let w,h,cx,cy,cz,turn,eyeY,target,distance,scale,anchor;
    if(zoom){
      w=3.2;h=w*9/16;cx=0;cy=1.48;cz=.15;turn=0;
      distance=cz+Math.max(h*1.045,w*1.045/aspect)/f;
      target=eyeY=cy;scale=0;anchor=0;
    }else if(tall){
      distance=Math.max(5.48,1.49/(f*aspect));
      w=Math.min(1.71,distance*aspect*f*.90);h=w*9/16;
      cx=0;cy=1.90+h;cz=-.16;turn=split?(index?-.1:.1):-.06;
      target=1.83;eyeY=2.17;scale=.61;anchor=0;
    }else{
      distance=Math.max(4.55,2.94/(f*aspect));
      w=1.81;h=w*9/16;cx=.88;cy=1.53;cz=-.10;turn=-.115;
      target=1.34;eyeY=1.94;scale=.92;anchor=-1.88;
    }
    const cos=Math.cos(turn),sin=Math.sin(turn);
    const point=(x,y,d)=>[cx+x*cos+d*sin,cy+y,cz-x*sin+d*cos];
    const quad=[point(-w,h,.062),point(w,h,.062),point(w,-h,.062),point(-w,-h,.062)];
    return {tall,zoom,w,h,cx,cy,cz,turn,distance,target,eyeY,scale,anchor,point,quad};
  }
  function frame(plan,box,palette,far){
    const {w,h,cy,turn,point}=plan;
    const ink=[.039,.065,.101,1],edge=[.105,.18,.25,1];
    box(point(0,0,-.044),[w+.071,h+.078,.079],edge,turn);
    box(point(0,0,.042),[w+.047,h+.055,.016],ink,turn);
    if(plan.zoom)return;
    box(point(0,.047-h-cy,.03),[w*.49,.055,.33],edge,turn);
    box(point(0,-(cy+h)/2,-.17),[w*.13,(cy-h)*.5,.095],ink,turn);
    box(point(0,-h-.036,.066),[w*.24,.011,.008],palette.accent,turn);
    if(far)return;
    for(const sign of [-1,1]){
      box(point(sign*(w+.047),h-.147,.046),[.026,.152,.022],palette.accent,turn);
      box(point(sign*(w-.095),h+.046,.046),[.123,.024,.022],palette.accent,turn);
    }
    box(point(w-.13,-h-.03,.075),[.031,.013,.009],[.38,1,.73,1],turn);
  }
  function camera(gl){
    const w=512,h=288;
    const target=gl.createFramebuffer(),depth=gl.createRenderbuffer(),texture=gl.createTexture();
    let alive=true,frames=0;
    function destroy(){
      if(!alive)return;
      alive=false;
      gl.deleteFramebuffer(target);gl.deleteRenderbuffer(depth);gl.deleteTexture(texture);
    }
    const previous=gl.getParameter(gl.FRAMEBUFFER_BINDING);
    try{
      gl.bindTexture(gl.TEXTURE_2D,texture);
      for(const key of [gl.TEXTURE_MIN_FILTER,gl.TEXTURE_MAG_FILTER])gl.texParameteri(gl.TEXTURE_2D,key,gl.LINEAR);
      for(const key of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,key,gl.CLAMP_TO_EDGE);
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,w,h,0,gl.RGBA,gl.UNSIGNED_BYTE,null);
      gl.bindRenderbuffer(gl.RENDERBUFFER,depth);
      gl.renderbufferStorage(gl.RENDERBUFFER,gl.DEPTH_COMPONENT16,w,h);
      gl.bindFramebuffer(gl.FRAMEBUFFER,target);
      gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,texture,0);
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.RENDERBUFFER,depth);
      if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)throw Error('Camera buffer unavailable');
    }catch(e){destroy();throw e}
    finally{
      gl.bindFramebuffer(gl.FRAMEBUFFER,previous);
      gl.bindTexture(gl.TEXTURE_2D,null);gl.bindRenderbuffer(gl.RENDERBUFFER,null);
    }
    function capture(draw){
      if(!alive)return;
      gl.bindFramebuffer(gl.FRAMEBUFFER,target);
      try{
        gl.viewport(0,0,w,h);
        gl.clearColor(.055,.16,.25,1);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
        draw(w,h);
        frames++;
      }finally{gl.bindFramebuffer(gl.FRAMEBUFFER,previous)}
    }
    return {capture,destroy,texture,stats:()=>({width:w,height:h,frames,colorBytes:w*h*4,depthBytes:w*h*2})};
  }
  root.WCMonitor=Object.freeze({layout,frame,camera});
})(globalThis);
