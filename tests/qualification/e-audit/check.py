#!/usr/bin/env python3
"""Independent integrity check for Stage E fresh circuit evidence (stdlib only)."""
from __future__ import annotations
import argparse, csv, hashlib, json, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
CIRCUIT = ROOT / 'research/bots/circuit'
REPORT = CIRCUIT / 'ensemble-fresh-report.json'
EVAL = CIRCUIT / 'circuit-ensemble-fresh-evaluation.csv'
STAGES = CIRCUIT / 'circuit-ensemble-fresh-stage-evaluation.csv'
FAILURES = CIRCUIT / 'circuit-ensemble-fresh-failures.csv'
ROUTES = {'full-eight-stop': (8, 8), 'heldout-three-stop': (12, 3)}
POLICIES = ('random', 'scripted', 'learned')


def read_csv(path):
    with path.open(newline='', encoding='utf-8') as f:
        return list(csv.DictReader(f))


def truth(value):
    if value in ('true', 'True', '1'): return True
    if value in ('false', 'False', '0'): return False
    raise ValueError(f'not a boolean CSV value: {value!r}')


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def audit(report, eval_rows, stage_rows, failure_rows, stage_csv_path=STAGES, failure_csv_path=FAILURES):
    errors, findings, checks = [], [], []
    def require(cond, message):
        if not cond: errors.append(message)
    require(report.get('id') == 'SYN-WC-CIRCUIT-ENSEMBLE-FRESH-v1', 'unexpected fresh report id')
    # Report artifact bytes and hashes must identify the exact raw inputs being audited.
    for name, path in [('circuit-ensemble-fresh-evaluation.csv', EVAL),
                       ('circuit-ensemble-fresh-stage-evaluation.csv', stage_csv_path),
                       ('circuit-ensemble-fresh-failures.csv', failure_csv_path)]:
        meta = report.get('artifacts', {}).get(name, {})
        require(path.exists(), f'missing artifact {path.name}')
        if path.exists():
            require(meta.get('bytes') == path.stat().st_size, f'{name}: byte count mismatch')
            require(meta.get('sha256') == digest(path), f'{name}: SHA-256 mismatch')
    checks.append('artifact sizes and SHA-256 pins')

    source_manifest = report.get('policyProvenance', {}).get('sourceManifest', {})
    for mode, meta in source_manifest.get('games', {}).items():
        source_path = ROOT / meta['path']
        require(source_path.exists(), f'{mode}: pinned source file is missing')
        if source_path.exists():
            require(digest(source_path) == meta.get('sha256'), f'{mode}: source SHA-256 differs from Stage B manifest')
    checks.append('eight mode source pins against packaged src/games files')

    learned = report.get('policyProvenance', {}).get('learnedTables', {})
    for mode, meta in learned.items():
        table_path = ROOT / 'research' / meta.get('file', '')
        require(table_path.exists(), f'{mode}: learned table artifact missing')
        if table_path.exists():
            require(digest(table_path) == meta.get('sha256'), f'{mode}: learned table artifact SHA-256 mismatch')
    harness_path = ROOT / 'research/bots/circuit/harness.js'
    harness = harness_path.read_text(encoding='utf-8')
    for marker in ('return aggregateTables(tables);', 'epsilon: 0', 'q.table = readTable(slot);', 'q.stopExploration?.();'):
        require(marker in harness, f'learned circuit loader no longer shows expected frozen-ensemble step: {marker}')
    checks.append('learned artifact pins and frozen all-run ensemble wiring')

    require(len(eval_rows) == 60, f'evaluation rows: expected 60, got {len(eval_rows)}')
    require(len(stage_rows) == 300, f'stage rows: expected 300, got {len(stage_rows)}')
    require(len(failure_rows) == sum(not truth(r['success']) for r in eval_rows),
            'failure CSV row count differs from failed circuit rows')
    eval_keys = {(r['route'], r['policy'], r['run']) for r in eval_rows}
    fail_keys = {(r['route'], r['policy'], r['run']) for r in failure_rows}
    expected_fail_keys = {(r['route'], r['policy'], r['run']) for r in eval_rows if not truth(r['success'])}
    require(fail_keys == expected_fail_keys, 'failure CSV is not the exact failed-row subset')
    require(len(eval_keys) == len(eval_rows), 'duplicate circuit evaluation key')
    checks.append('complete raw CSV row counts and failed-row retention')

    summary = {(x['route'], x['policy']): x for x in report.get('summary', [])}
    for route, (reps, stops) in ROUTES.items():
        for policy in POLICIES:
            rows = [r for r in eval_rows if r['route'] == route and r['policy'] == policy]
            require(len(rows) == reps, f'{route}/{policy}: expected {reps} rows, got {len(rows)}')
            wins = sum(truth(r['success']) for r in rows)
            mean_stops = sum(int(r['successfulStops']) for r in rows) / len(rows) if rows else None
            rec = summary.get((route, policy))
            require(rec is not None, f'missing summary {route}/{policy}')
            if rec:
                require(rec.get('episodes') == reps, f'{route}/{policy}: report episodes disagree')
                require(rec.get('complete') == wins, f'{route}/{policy}: report complete count disagrees with raw CSV')
                if mean_stops is not None:
                    require(abs(rec.get('meanStops', -999) - mean_stops) < 1e-12,
                            f'{route}/{policy}: report meanStops disagrees with raw CSV')
                fc = {slot: sum(r['failureSlot'] == slot for r in rows) for slot in rec.get('failureCounts', {})}
                require(fc == rec.get('failureCounts'), f'{route}/{policy}: first-failure counts disagree with raw CSV')
            for row in rows:
                require(int(row['totalStops']) == stops, f'{route}/{policy}/{row["run"]}: totalStops mismatch')
                require(truth(row['success']) == (int(row['successfulStops']) == stops),
                        f'{route}/{policy}/{row["run"]}: completion does not equal all-stop wins')
    checks.append('recomputed route/policy summaries and all-stop completion')

    stage_index = {}
    score_loss_rows = 0
    for r in stage_rows:
        key = (r['route'], r['policy'], r['run'], r['slot'])
        require(key not in stage_index, f'duplicate stage key {key}')
        stage_index[key] = r
        require(int(r['decisions']) >= 0, f'negative decisions at {key}')
        win = truth(r['success'])
        term = truth(r['terminal'])
        require(not win or (term and r['outcome'] == 'win'), f'nonterminal/non-win marked successful at {key}')
        require(term or r['outcome'] == 'cap', f'nonterminal stage not labeled cap at {key}')
        require(bool(r['digest']), f'missing replay digest at {key}')
        raw_score = r.get('score', '')
        if raw_score == '[object Object]':
            score_loss_rows += 1
        elif term:
            try:
                score_obj = json.loads(raw_score)
                require(isinstance(score_obj, dict), f'terminal score is not typed JSON object at {key}')
                if isinstance(score_obj, dict):
                    require(score_obj.get('outcome') == r['outcome'], f'typed score outcome disagrees at {key}')
                    require('score' in score_obj, f'typed score object missing score at {key}')
            except (TypeError, json.JSONDecodeError):
                errors.append(f'terminal score is not valid JSON at {key}')
        else:
            require(raw_score in ('', 'null'), f'nonterminal stage unexpectedly has result score at {key}')
    if score_loss_rows:
        findings.append(f'typed score lost as [object Object] in {score_loss_rows}/{len(stage_rows)} stage rows')
    for r in eval_rows:
        slots = [s for s in stage_rows if s['route'] == r['route'] and s['policy'] == r['policy'] and s['run'] == r['run']]
        successes = sum(truth(s['success']) for s in slots)
        require(successes == int(r['successfulStops']), f'{r["route"]}/{r["policy"]}/{r["run"]}: successfulStops disagrees with raw stage rows')
        failed = next((s for s in slots if not truth(s['success'])), None)
        require((failed['slot'] if failed else '') == r['failureSlot'], f'{r["route"]}/{r["policy"]}/{r["run"]}: failureSlot disagrees with stage rows')
        require((failed['outcome'] if failed else '') == r['failureOutcome'], f'{r["route"]}/{r["policy"]}/{r["run"]}: failureOutcome disagrees with stage rows')
    checks.append('native stage terminal/result and circuit-to-stage reconciliation')

    refs = report.get('failureAnalysis', {}).get('files', {})
    expected_refs = {'allStops': stage_csv_path.name, 'failedCircuits': failure_csv_path.name}
    if refs != expected_refs:
        findings.append(f'failureAnalysis file references stale or mismatched: {refs!r}')
    # Keep a useful detection signal in JSON without treating the two repairable metadata
    # defects as an arithmetic failure after parent regenerates evidence.
    status = 'PASS' if not errors and not findings else ('FAIL' if errors else 'PASS_WITH_FINDINGS')
    return {'status': status, 'checks': checks, 'findings': sorted(set(findings)), 'errors': errors,
            'counts': {'circuits': len(eval_rows), 'stages': len(stage_rows), 'failedCircuits': len(failure_rows)},
            'summary': report.get('summary', [])}


def load_inputs():
    return (json.loads(REPORT.read_text()), read_csv(EVAL), read_csv(STAGES), read_csv(FAILURES))


def negative_probes():
    """Mutate independent in-memory copies and ensure primary invariants reject them."""
    report, ev, st, fail = load_inputs()
    probes = []
    bad_ev = [dict(x) for x in ev]
    bad_ev[0]['success'] = 'not-a-bool'
    try:
        audit(report, bad_ev, st, fail)
        probes.append(False)
    except ValueError:
        probes.append(True)
    bad_fail = fail[:-1]
    result = audit(report, ev, st, bad_fail)
    probes.append(any('failure CSV' in e for e in result['errors']))
    bad_stage = [dict(x) for x in st]
    bad_stage[0]['success'] = 'false' if truth(bad_stage[0]['success']) else 'true'
    result = audit(report, ev, bad_stage, fail)
    probes.append(any('successfulStops disagrees' in e or 'failureSlot disagrees' in e for e in result['errors']))
    bad_score = [dict(x) for x in st]
    bad_score[0]['score'] = '[object Object]'
    result = audit(report, ev, bad_score, fail)
    probes.append(any('typed score lost' in f for f in result['findings']))
    bad_report = dict(report)
    bad_report['failureAnalysis'] = {'files': {'allStops':'circuit-stage-evaluation.csv','failedCircuits':'circuit-failures.csv'}}
    result = audit(bad_report, ev, st, fail)
    probes.append(any('failureAnalysis file references' in f for f in result['findings']))
    if not all(probes): raise AssertionError(f'negative probes did not catch injected corruptions: {probes}')
    return {'status': 'PASS', 'probes': ['invalid boolean encoding rejected', 'omitted failure row detected', 'mutated stage outcome detected', 'object-to-string score loss detected', 'stale failure path detected']}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--self-test', action='store_true', help='run in-memory negative corruption probes only')
    ap.add_argument('--json', action='store_true', help='print machine-readable audit result')
    args = ap.parse_args()
    if args.self_test:
        result = negative_probes()
    else:
        report, ev, st, fail = load_inputs()
        result = audit(report, ev, st, fail)
    rendered = json.dumps(result, indent=2, sort_keys=True)
    if args.json: print(rendered)
    else:
        print(f"E-audit {result['status']}: {result.get('counts', {}).get('circuits', 'negative probes')} circuits")
        for item in result.get('findings', []): print('FINDING:', item)
        for item in result.get('errors', []): print('ERROR:', item)
    if result['status'] == 'FAIL': return 1
    if args.self_test and result['status'] != 'PASS': return 1
    return 0

if __name__ == '__main__':
    sys.exit(main())
