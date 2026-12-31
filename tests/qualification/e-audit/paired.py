#!/usr/bin/env python3
"""Independent, CPU-only audit of the Stage E paired panorama artifact."""
from __future__ import annotations
import argparse, copy, hashlib, json, math, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
STUDY = ROOT / 'research/qualification/circuit'
PLAN_PATH = STUDY / 'plan.json'
PAN_PATH = STUDY / 'panorama.json'
RES_PATH = STUDY / 'resources.json'
OLD_PATH = ROOT / 'research/bots/circuit/ensemble-fresh-report.json'
MODES = [f'G{i:02}' for i in range(1, 9)]
POLICIES = ['random', 'scripted', 'learned']


def read(path): return json.loads(path.read_text(encoding='utf-8'))
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()


def audit(plan, panorama, resources, old):
    errors, notes, checks = [], [], []
    def need(condition, message):
        if not condition: errors.append(message)
    need(panorama.get('id') == plan.get('id') == 'WC-E-PANORAMA-1', 'plan/panorama identity mismatch')
    need(plan.get('candidate') == sha(ROOT / 'releases/D-RC5/World-Circuit.html'), 'candidate digest does not match sealed RC5 HTML')
    need(len(plan.get('seeds', [])) == 8 and len(set(plan.get('seeds', []))) == 8, 'plan needs eight unique route seeds')
    need(plan.get('policies') == POLICIES, 'policy set/order differs from expected paired conditions')
    pins = panorama.get('pins', {})
    for rel, expected in pins.items():
        p = (STUDY / rel).resolve()
        need(p.exists(), f'missing pinned input {rel}')
        if p.exists(): need(sha(p) == expected, f'pin mismatch for {rel}')
    for rel in ('plan.json', 'evaluate.cjs'):
        need(rel in pins, f'missing evaluator provenance pin {rel}')
    checks.append('candidate, plan and evaluator input pins')

    routes = panorama.get('routes', [])
    need(len(routes) == 24, f'expected 24 paired routes, got {len(routes)}')
    key_to_route = {}
    for route in routes:
        key = (route.get('trial'), route.get('policy'))
        need(key not in key_to_route, f'duplicate route key {key}')
        key_to_route[key] = route
        trial, policy = key
        need(policy in POLICIES and isinstance(trial, int) and 0 <= trial < 8, f'invalid route key {key}')
        if isinstance(trial, int) and 0 <= trial < len(plan.get('seeds', [])):
            need(route.get('seed') == plan['seeds'][trial], f'route seed mismatch at {key}')
        stages = route.get('stages', [])
        need(len(stages) == 8, f'{key}: expected all eight stages, got {len(stages)}')
        need(set(s.get('mode') for s in stages) == set(MODES), f'{key}: missing or unexpected stage mode')
        need(len({s.get('mode') for s in stages}) == len(stages), f'{key}: duplicate stage mode')
        stage_wins = sum(bool(s.get('win')) for s in stages)
        need(route.get('wins') == stage_wins, f'{key}: route wins do not reconcile to stages')
        need(abs(route.get('normalizedReward', -9) - stage_wins / 8) < 1e-12, f'{key}: normalized reward mismatch')
        need(route.get('complete') is (stage_wins == 8), f'{key}: completion is not all eight wins')
        g06 = next((s for s in stages if s.get('mode') == 'G06'), {})
        crossings = g06.get('transfers', [])
        need(route.get('crossings') == len(crossings), f'{key}: route/G06 crossing count mismatch')
        need(route.get('fullyTraversed') is (all(s.get('terminal') for s in stages) and bool(crossings)),
             f'{key}: fullyTraversed does not match terminal stages and G06 crossing')
        for stage in stages:
            mode = stage.get('mode')
            need(stage.get('policy') == policy and stage.get('trial') == trial, f'{key}: stage pairing mismatch at {mode}')
            need(stage.get('replayMatched') is True, f'{key}/{mode}: replay was not matched')
            need(stage.get('illegal') == 0, f'{key}/{mode}: illegal action recorded')
            need(stage.get('decisions', -1) >= 0, f'{key}/{mode}: invalid decision count')
            need(bool(stage.get('startDigest')) and bool(stage.get('actionDigest')) and bool(stage.get('observationDigest')),
                 f'{key}/{mode}: missing replay digest')
            need(bool(stage.get('nativeDigest')), f'{key}/{mode}: missing native digest')
            need(math.isfinite(stage.get('reward', float('nan'))), f'{key}/{mode}: non-finite native reward')
            need(stage.get('outcome') in ('win', 'loss', 'draw', 'cap'), f'{key}/{mode}: invalid outcome')
            need(stage.get('win') is (stage.get('outcome') == 'win'), f'{key}/{mode}: win/outcome mismatch')
            need(stage.get('terminal') is (stage.get('outcome') != 'cap'), f'{key}/{mode}: terminal/cap mismatch')
            if stage.get('mode') == 'G06':
                prev_tick = -1
                ball_ids = set()
                for transfer in crossings:
                    need(transfer.get('from') != transfer.get('to'), f'{key}: G06 transfer does not change venue')
                    need(transfer.get('tick', -1) > prev_tick, f'{key}: G06 transfer ticks are not strictly increasing')
                    prev_tick = transfer.get('tick', -1)
                    ball_ids.add(transfer.get('ballId'))
                need(len(ball_ids) <= 1 and None not in ball_ids, f'{key}: G06 chain changes or loses ball identity')
        visits = route.get('visits', [])
        need(len(visits) == 2, f'{key}: expected portal guest and G06 side-rally visit')
        by_route = {v.get('route'): v for v in visits}
        portal, side = by_route.get('portal-guest', {}), by_route.get('side-rally', {})
        need(portal.get('parent') == 'G01' and portal.get('child') == 'G04', f'{key}: portal guest relation mismatch')
        need(side.get('child') == 'G06' and side.get('parent') in ('G05','G07','G08'), f'{key}: G06 host relation mismatch')
        for visit in visits:
            need(visit.get('before') == visit.get('after'), f'{key}: parent snapshot changed during child visit')
            need(visit.get('returned') is True and visit.get('hostAwards') == 0, f'{key}: host restoration/award mismatch')
    need(set(key_to_route) == {(i, p) for i in range(8) for p in POLICIES}, 'route trial/policy matrix incomplete')
    for trial in range(8):
        seeds = {key_to_route[(trial,p)].get('seed') for p in POLICIES if (trial,p) in key_to_route}
        need(len(seeds) == 1 and next(iter(seeds), None) == plan['seeds'][trial], f'trial {trial}: policies are not seed-paired')
        policy_seeds = [s.get('policySeed') for p in POLICIES for s in key_to_route.get((trial,p), {}).get('stages', [])]
        need(len(policy_seeds) == len(set(policy_seeds)), f'trial {trial}: policy seed collision')
    checks.append('24 routes, paired circuit seeds, 192 complete stage rows and retained failures')

    calc = []
    for policy in POLICIES:
        if any((i,policy) not in key_to_route for i in range(8)):
            continue
        these = [key_to_route[(i,policy)] for i in range(8)]
        stages = [s for r in these for s in r['stages']]
        mode_rows = []
        for mode in MODES:
            per = [s for s in stages if s['mode'] == mode]
            mode_rows.append({'mode':mode,'wins':sum(s['win'] for s in per),
                              'draws':sum(s['outcome']=='draw' for s in per),'trials':len(per),
                              'meanNativeReturn':sum(s['reward'] for s in per)/len(per) if per else None})
        calc.append({'policy':policy,'episodes':len(these),'completed':sum(r['complete'] for r in these),
                     'traversed':sum(r['fullyTraversed'] for r in these),
                     'stopsWon':sum(s['win'] for s in stages),
                     'meanReward':sum(r['normalizedReward'] for r in these)/len(these),
                     'crossings':sum(r['crossings'] for r in these),
                     'decisions':sum(s['decisions'] for s in stages),
                     'caps':sum(not s['terminal'] for s in stages),
                     'illegal':sum(s['illegal'] for s in stages),
                     'replays':sum(s['replayMatched'] for s in stages),'modes':mode_rows})
    if len(calc) == len(POLICIES):
        need(calc == panorama.get('summary'), 'panorama summary differs from independently recomputed routes/stages')
    need(panorama.get('transitions', 0) <= plan['limits']['maxTransitions'], 'transition budget exceeded')
    checks.append('independent route and per-mode summary arithmetic')

    cost_rows = resources.get('costs', [])
    need(len(cost_rows) == 192, f'resource timing rows: expected 192, got {len(cost_rows)}')
    need(resources.get('elapsedSeconds', float('inf')) <= plan['limits']['wallSeconds'], 'elapsed time limit exceeded')
    need(resources.get('maxRssKiB', float('inf')) * 1024 <= plan['limits']['peakRSSBytes'], 'peak RSS limit exceeded')
    need(panorama.get('transitions') <= plan['limits']['maxTransitions'], 'recorded transitions exceed plan')
    checks.append('reported resource bounds')

    # Verify the previous paired-style fresh evidence independently from its raw summary.
    old_summary = []
    for policy in POLICIES:
        r = next(x for x in old['summary'] if x['route']=='full-eight-stop' and x['policy']==policy)
        old_summary.append({'policy':policy,'completed':r['complete'],'stopsWon':round(r['meanStops']*r['episodes']),
                            'meanStops':r['meanStops']})
    comparison=[]
    for policy in POLICIES:
        current = next((x for x in calc if x['policy']==policy), None)
        previous = next(x for x in old_summary if x['policy']==policy)
        if current is not None:
            comparison.append({'policy':policy,'oldCompleted':previous['completed'],'newCompleted':current['completed'],
                               'oldStopsWon':previous['stopsWon'],'newStopsWon':current['stopsWon'],
                               'oldMeanStops':previous['meanStops'],'newMeanStops':current['meanReward']*8})
    checks.append('prior fresh-set headline comparison')

    evaluator = (STUDY / 'evaluate.cjs').read_text(encoding='utf-8')
    required = ['function scoped(index,obs)', "if(index===7) {", 'const choice=playback ? playback[tape.length] : H.actionFor(policy,obs);',
                "const before=digest(env.observe());", "const after=digest(env.observe());", "assert.equal(before,after);",
                "assert.equal(ballId,next.state.ball.id);", "assert.equal(e.from,venue);", "assert.notEqual(e.from,e.to);"]
    for needle in required: need(needle in evaluator, f'evaluator is missing expected boundary/restoration check: {needle}')
    tape_saved = 'actionTape' in panorama or 'tape' in panorama
    if not tape_saved:
        notes.append('Action tapes/public observation transcripts are replayed in-process but not serialized; saved evidence supports digest/replay-match checks, not independent post-run action replay.')
    notes.append('Route seeds pair policies, but eight route seeds are not eight independent maps: G02 content is fixed; G03 P03, G04 room 1 and G07 route 107 are reused; G01 stays in one order family; G06 uses three venues selected by the suspended parent; G08 adds only eight distinct held-out permutations.')
    notes.append('All eight full-route completion counts are zero. These are deterministic simulator studies with in-process replay, not browser/product/physical-input qualification.')
    checks.append('source boundary checks and explicit evidence limits')
    return {'status':'PASS' if not errors else 'FAIL','checks':checks,'errors':errors,'notes':notes,
            'counts':{'routeRows':len(routes),'stageRows':sum(len(x.get('stages',[])) for x in routes),
                      'failedStages':sum(not x.get('win') for r in routes for x in r.get('stages',[])),
                      'fullyTraversedRoutes':sum(bool(x.get('fullyTraversed')) for x in routes)},
            'summary':calc,'comparisonToPriorFresh':comparison,
            'resources':{k:resources.get(k) for k in ('cpuSeconds','elapsedSeconds','maxRssKiB')},
            'pins':pins}


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--self-test',action='store_true')
    ap.add_argument('--json',action='store_true')
    ap.add_argument('--check',action='store_true',help='compare the existing audit without writing')
    args=ap.parse_args()
    plan,pan,res,old=read(PLAN_PATH),read(PAN_PATH),read(RES_PATH),read(OLD_PATH)
    result=audit(plan,pan,res,old)
    if args.self_test:
        bad=copy.deepcopy(pan); bad['routes'].pop()
        if audit(plan,bad,res,old)['status']!='FAIL': raise AssertionError('missing route probe was not detected')
        bad=copy.deepcopy(pan); bad['routes'][0]['stages'][0]['win']=not bad['routes'][0]['stages'][0]['win']
        if audit(plan,bad,res,old)['status']!='FAIL': raise AssertionError('mutated stage outcome probe was not detected')
        print('paired-audit negative probes PASS (missing route, flipped stage result)')
        return 0
    out=STUDY.parent.parent.parent / 'tests/qualification/e-audit/paired-audit.json'
    if args.check:
        if read(out)!=result: raise AssertionError('stale paired audit')
    else:
        out.write_text(json.dumps(result,indent=2,sort_keys=True)+'\n',encoding='utf-8')
    if args.json: print(json.dumps(result,indent=2,sort_keys=True))
    else:
        print(f"paired audit {result['status']}: {result['counts']}")
        for item in result['errors']: print('ERROR:',item)
    return 0 if result['status']=='PASS' else 1

if __name__=='__main__': sys.exit(main())
