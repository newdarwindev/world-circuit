'use strict';
const fs=require('node:fs');
const path=require('node:path');
const audit=require('./audit.cjs');
const report=audit.writeAudit();
report.highPriorityFindings=[
  {mode:'camera-tag',priority:'high',finding:'Seat 1 Owl held focus is coded KeyF, but keyboard classifier attributes KeyF to Seat 0. The focus touch button also lacks data-seat and is recorded as Seat 0.',recommendedFix:'Map KeyF to Seat 1 in duo context and add data-seat="1" to focus; make held-button pad mapping use a distinct P2 focus control.'},
  {mode:'camera-tag',priority:'high',finding:'The left preset maps Seat 1 J/L to ArrowLeft/Right, then the camera-tag seat classifier labels those codes Seat 0.',recommendedFix:'Use mode-aware P2 remaps or disable conflicting preset mappings while the duo role is active.'},
  {mode:'zoo-shift',priority:'high',finding:'Desk Raid left preset remaps P2 J/K/L/I/U into arrow/Space keys and Seat 0. Alternate preset maps P1 F fit/claim to D, and remaps Q movement to Space.',recommendedFix:'Keep Desk Raid role keys native or provide per-activity mappings which preserve the full P1 and P2 action sets.'},
  {mode:'windowball',priority:'high',finding:'Alternate layout remaps P1 Q/E/S/D to Space/W/A/S; several turn into pause/start or unrelated directions. Right gamepad seat-1 mapping itself resolves correctly.',recommendedFix:'Protect Windowball court keys from the alternate preset; label right-side touch buttons with data-seat="1" for input records.'},
  {mode:'perspective-break',priority:'medium',finding:'P2 keyboard arrows and controller mapping resolve to Seat 1. The P1 touch controls have no data-seat attributes, so P2 left/right/primary/secondary touch actions are logged as Seat 0.',recommendedFix:'Set data-seat="0"/"1" on both touch pad groups.'},
  {mode:'world-anarchy',priority:'medium',finding:'Alternate layout remaps E (bridge) to W (jump).',recommendedFix:'Preserve E in this mode or use an explicit mode-specific binding.'},
  {mode:'portal-arcade',priority:'medium',finding:'Left layout remaps U (Quiet Circuit undo) to Space (rotate right); alternate layout only maps Q to a working Space action in the reviewed key vocabulary.',recommendedFix:'Keep U as undo in Quiet Circuit and provide activity-specific remaps.'},
  {mode:'director-cut',priority:'review',finding:'Two-seat rounds pass the same 1–6 action pads between turns; controls.js has no seat-1 mapping and records digit actions as Seat 0.',recommendedFix:'Either explicitly label this as one shared keyboard/seat record, or pass current turn seat metadata into input recording.'}
];
report.greenCoverage=['G01 native arrows and left remap','G02 native Desk Raid seat 1','G04 native J/L seat 1','G06 seat-1 gamepad d-pad and primary','G07 P2 keyboard arrows and controller','G08 native digit actions remain unchanged'];
const output=path.join(__dirname,'report.json');
fs.writeFileSync(output,JSON.stringify(report,null,2)+'\n',{mode:0o600});
const reds=report.fixtureResults.filter(x=>x.class==='red').length,greens=report.fixtureResults.filter(x=>x.class==='green').length;
process.stdout.write(JSON.stringify({output:path.relative(path.resolve(__dirname,'../../..'),output),redFixtures:reds,greenFixtures:greens,
  archivedGameSnapshotsIdentical:Object.values(report.sourceSet.games).every(x=>x.byteIdentical),
  commonInputUnchanged:report.sourceSet.commonInputUnchanged,padFixtures:report.padFixtures})+'\n');
