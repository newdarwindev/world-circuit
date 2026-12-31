// Native display extension. The registered function has no input channel.
((mode, reader) => {
  const kinds = new Set(('floor wall platform bridge ramp building screen pedestal crate block tile grid rock tree shrub leaf portal ring hoop gate target token star coin gem ball paddle batwing player enemy friend monster creature paw eye runner camera cone ray trail beam bolt arrow flag key goal pickup heart shield hazard spike lava fire water wave cloud shadow ship drone sun moon light rail bell box chair desk door car courier parcel bird egg nest fish shelf cart comet frog owl cat eagle ganesha lion bear panda otter tiger bat wolf fox leopard beetle').split(' '));
  const valid = (x, min, max) => Number.isFinite(x) && x >= min && x <= max;
  const round = v => Math.round(v * 100) / 100;
  const frame = () => {
    const items = [];
    let rejected = 0;
    const emit = (kind,x,y,w,h,angle=0,style=0,layer=0) => {
      if (items.length >= 150 || !kinds.has(kind) || !valid(x,-32768,32768) || !valid(y,-32768,32768) ||
          !valid(w,0,32768) || !valid(h,0,32768) || !Number.isFinite(angle) ||
          !Number.isInteger(style) || !valid(style,0,9) || !Number.isInteger(layer) || !valid(layer,0,3)) {
        rejected++;
        return;
      }
      if (w < .01 || h < .01) return;
      items.push([kind,round(x),round(y),round(w),round(h),round(angle%360),style,layer]);
    };
    const data = reader(emit);
    if (!data || !(data.board instanceof Element) || !data.board.isConnected || !items.length) return null;
    const {board, variant, phase, width:w, height:h} = data;
    if (!/^[a-z0-9-]{1,36}$/.test(variant) || !['ready','play','paused','watch','finish'].includes(phase) ||
        !valid(w,4,8192) || !valid(h,4,8192)) return null;
    const b = board.getBoundingClientRect();
    const css = getComputedStyle(board);
    if (css.visibility !== 'visible' || Number(css.opacity) < .01 || b.width <= 1 || b.height <= 1) return null;
    const left = board.clientLeft || 0, top = board.clientTop || 0;
    const raster = board.tagName.toLowerCase() === 'canvas';
    const rect = [b.left+(raster?left:0), b.top+(raster?top:0), b.width-(raster?2*left:0), b.height-(raster?2*top:0)];
    if (rect[0] > innerWidth || rect[1] > innerHeight || rect[0]+rect[2] < 0 || rect[1]+rect[3] < 0) return null;
    const cue = data.cue;
    const extra = {};
    if (cue && mode === 'director-cut' &&
        [cue.arena,cue.lead,cue.action,cue.actor,cue.ms,cue.span,cue.index,cue.scene].every(Number.isInteger) &&
        valid(cue.arena,0,2) && valid(cue.lead,0,1) && valid(cue.actor,-1,1) && valid(cue.action,-1,5) &&
        valid(cue.ms,0,cue.span) && valid(cue.span,1,15000) && valid(cue.index,0,128) &&
        Array.isArray(cue.actors) && cue.actors.length === 2 && cue.actors.every(v=>['fox','cat','beetle'].includes(v))) {
      extra.cue=cue;
    }
    return {v:1, mode, variant, phase, rejected, ...extra, size:[round(w),round(h)], local:rect.map(round),
            frame:[innerWidth,innerHeight], items};
  };
  Object.defineProperty(window,'WCBoardRead',{value:frame});
})(/* MODE */, /* READER */);
