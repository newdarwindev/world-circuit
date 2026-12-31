/* Alternate keys never erase a required control or steal a partner's keys.
   Keys in text fields and native selectors keep their browser behavior. */
((root,build)=>{
  'use strict';
  const api=build();
  if(typeof module==='object'&&module.exports)module.exports=api;
  else Object.defineProperty(root,'WCLayouts',{value:api});
})(globalThis,()=>{
  'use strict';
  const arrows=Object.freeze({KeyI:'ArrowUp',KeyJ:'ArrowLeft',KeyK:'ArrowDown',KeyL:'ArrowRight',KeyU:'Space'});
  const movement=Object.freeze({KeyE:'KeyW',KeyS:'KeyA',KeyD:'KeyS',KeyF:'KeyD'});
  const shift=Object.freeze({...movement,KeyQ:'Space'});
  const none=Object.freeze({});
  const rows={
    'portal-arcade':[
      [{...arrows,Space:'KeyU'},'I J K L move. U acts. Space undoes a turn in Quiet Circuit.'],
      [{KeyQ:'Space'},'Q also acts. Use the arrows to move.']],
    'zoo-shift':[[none,'Use station labels. Both players keep their original keys.'],
      [none,'Keep the original keys for the four activities so each player has a separate station.']],
    'game-mutation':[[arrows,'J and L move. U acts.'],[{KeyQ:'Space'},'Q also acts. Use the arrows to move.']],
    'camera-tag':[[none,'J and L pan Owl. I J K L is reserved for two-player control.'],
      [{...shift,KeyA:'KeyF'},'Lion moves with E S D F and dashes with Q. Owl pans with J / L, snaps with K and focuses with A.']],
    'world-anarchy':[[arrows,'J and L move. U jumps. E builds a bridge.'],
      [{...shift,KeyW:'KeyE'},'S and F move. Q or E jumps. W builds a bridge.']],
    'windowball':[[arrows,'I and K also move Owl. U toggles play.'],
      [{...movement,KeyW:'KeyE',Space:'KeyQ'},'Cat moves with E / D, hits with F and aims through windows with Q or Space / W. P pauses. Owl keeps the arrow keys.']],
    'perspective-break':[[arrows,'Player two uses J / L and I. Player one uses A / D and W.'],
      [shift,'Player one uses S / F and E. Player two uses the arrow keys.']],
    'director-cut':[[none,'Use the six numbered cues or tap their shapes.'],[none,'Use the six numbered cues or tap their shapes.']]
  };
  const modes=Object.keys(rows);
  for(const row of Object.values(rows))for(const [map] of row)Object.freeze(map);
  const select=(layout,id)=>Object.hasOwn(rows,id)?rows[id][layout==='left'?0:layout==='alternate'?1:-1]:null;
  function bindings(layout,id){return select(layout,id)?.[0]||none}
  function tip(layout,id){return select(layout,id)?.[1]||''}
  return Object.freeze({modes:Object.freeze(modes),bindings,tip});
});
