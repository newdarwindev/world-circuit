#!/usr/bin/env python3
"""Independently audit live_timing.py JSON and raw rAF traces."""
import argparse
import hashlib
import json
import math
import statistics
from pathlib import Path

TARGET_MS = 16.667
SUMMARY_FLOAT_KEYS = ('p50_ms', 'p95_ms', 'p99_ms', 'max_ms', 'mean_ms')


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def percentile(values, p):
    if not values:
        return None
    ordered = sorted(values)
    pos = (len(ordered) - 1) * p / 100
    lo, hi = math.floor(pos), math.ceil(pos)
    return ordered[lo] + (ordered[hi] - ordered[lo]) * (pos - lo)


def summarize(frames):
    deltas = [float(frames[i]) - float(frames[i - 1]) for i in range(1, len(frames))]
    return {
        'raf_callbacks': len(frames), 'intervals': len(deltas), 'target_ms': TARGET_MS,
        'p50_ms': percentile(deltas, 50), 'p95_ms': percentile(deltas, 95),
        'p99_ms': percentile(deltas, 99), 'max_ms': max(deltas) if deltas else None,
        'mean_ms': statistics.fmean(deltas) if deltas else None,
        'deadline_misses_gt_16_667_ms': sum(d > TARGET_MS for d in deltas),
        'estimated_dropped_frames': sum(max(0, math.floor(d / TARGET_MS + .5) - 1) for d in deltas),
        'actual_ms': float(frames[-1]) - float(frames[0]) if len(frames) > 1 else 0,
        'delta_values_ms': deltas,
    }


def interval_evidence(frames, entries):
    out = []
    for i in range(1, len(frames)):
        start, end = float(frames[i - 1]), float(frames[i])
        delta = end - start
        if delta <= TARGET_MS:
            continue
        matched = []
        for event in entries:
            e_start = float(event.get('start', 0))
            e_end = e_start + float(event.get('duration', 0))
            if e_start <= end and e_end >= start:
                scripts = event.get('scripts') or []
                matched.append({
                    'type': event.get('type'), 'start_ms': e_start, 'duration_ms': event.get('duration'),
                    'blocking_ms': event.get('blocking'),
                    'script_evidence': scripts,
                })
        out.append({'interval_index': i, 'start_ms': start, 'end_ms': end, 'delta_ms': delta,
                    'cause_status': 'associated_long_entry_no_proven_causality' if matched else 'unknown_no_long_entry',
                    'overlapping_long_entries': matched})
    return out


def compare_summary(stored, recomputed):
    mismatches = []
    for key in ('raf_callbacks', 'intervals', 'deadline_misses_gt_16_667_ms', 'estimated_dropped_frames'):
        if stored.get(key) != recomputed.get(key):
            mismatches.append({'field': key, 'stored': stored.get(key), 'recomputed': recomputed.get(key)})
    for key in SUMMARY_FLOAT_KEYS + ('actual_ms',):
        a, b = stored.get(key), recomputed.get(key)
        if a is None or b is None:
            if a != b:
                mismatches.append({'field': key, 'stored': a, 'recomputed': b})
        elif not math.isclose(float(a), float(b), rel_tol=0, abs_tol=1e-8):
            mismatches.append({'field': key, 'stored': a, 'recomputed': b})
    return mismatches


def review(result_dir, app_path=None):
    result_dir = result_dir.resolve()
    summary_path = result_dir / 'live_timing.json'
    if not summary_path.is_file():
        raise ValueError(f'missing summary: {summary_path}')
    stored = json.loads(summary_path.read_text())
    app_check = None
    if app_path is not None:
        app_path = app_path.resolve()
        app_hash = sha256(app_path)
        app_check = {'path': str(app_path), 'sha256': app_hash,
                     'matches_summary': app_hash == stored.get('app_sha256')}
    cases = []
    errors = []
    for trace in stored.get('traces', []):
        raw_path = result_dir / trace['raw']
        raw_hash = sha256(raw_path)
        raw = json.loads(raw_path.read_text())
        raw_case = {'workload': trace.get('workload'), 'raw_path': str(raw_path),
                    'raw_sha256': raw_hash, 'raw_pin_matches': raw_hash == trace.get('trace_sha256'),
                    'duration_requested_s': trace.get('duration_requested_s'),
                    'scripted_moves_verified': trace.get('scripted_moves_verified'),
                    'expected_move_count_from_duration': int(trace.get('duration_requested_s', 0)) * 2,
                    'action_count_matches_expected': trace.get('scripted_moves_verified') == int(trace.get('duration_requested_s', 0)) * 2,
                    'actions_late_50ms': trace.get('actions_late_50ms'),
                    'action_timestamp_evidence_in_raw': any('actions' in block or 'inputs' in block for block in raw.values() if isinstance(block, dict)),
                    'simulation_ticks': trace.get('simulation_ticks'), 'contexts': {}}
        for context_name in ('hub', 'game'):
            context = raw.get(context_name)
            if not isinstance(context, dict) or not isinstance(context.get('frames'), list):
                errors.append(f'{trace.get("raw")}: missing {context_name}.frames')
                continue
            stats = summarize(context['frames'])
            intervals = interval_evidence(context['frames'], context.get('long', []))
            stored_context = trace.get(context_name, {})
            mismatches = compare_summary(stored_context, stats)
            unknown = sum(row['cause_status'] == 'unknown_no_long_entry' for row in intervals)
            associated = len(intervals) - unknown
            stats.pop('delta_values_ms')
            raw_case['contexts'][context_name] = {
                'recomputed': stats, 'summary_matches_raw': not mismatches, 'summary_mismatches': mismatches,
                'raw_long_entry_counts': {kind: sum(row.get('type') == kind for row in context.get('long', []))
                                          for kind in ('longtask', 'long-animation-frame')},
                'strict_deadline_miss_intervals': len(intervals), 'associated_with_long_entry': associated,
                'unknown_cause': unknown, 'interval_evidence': intervals,
                'strict_p95_within_16_667_ms': stats['p95_ms'] is not None and stats['p95_ms'] <= TARGET_MS,
            }
            if mismatches:
                errors.append(f'{trace.get("raw")}/{context_name}: summary mismatch')
        cases.append(raw_case)
    move_counts = [case.get('scripted_moves_verified') for case in cases]
    equal_move_counts = bool(move_counts) and len(set(move_counts)) == 1
    report = {
        'schema': 'wc-live-timing-independent-review-v1', 'summary_path': str(summary_path),
        'summary_sha256': sha256(summary_path), 'source_app': app_check,
        'recorded_app_sha256': stored.get('app_sha256'), 'status_from_driver': stored.get('status'),
        'browser': stored.get('browser'), 'geometry': stored.get('geometry'), 'requested_seconds': stored.get('seconds'),
        'cases': cases,
        'workload_assessment': {
            'counts_equal_across_cases': equal_move_counts,
            'counts_equal_meaning_verified_action_count_only': True,
            'actual_action_timestamps_in_raw': False,
            'schedule_from_driver': 'two ordinary ArrowLeft/ArrowRight keyboard inputs per second against a host monotonic schedule; the loop asserts visible state changes',
            'matched_workload_limit': 'Summary records action totals and >50 ms host lateness only. Raw traces contain rAF timestamps and Long Task/Long Animation Frame entries, but no per-input event times, state transitions, or host-to-browser delivery timestamps; equal counts do not prove equal spacing or input/render latency.',
            'view_limit': 'CSS viewport from driver summary; cast variant and renderer fields are retained per case. No physical presentation or device measurement.',
        },
        'strict_target_assessment': {
            'target_ms': TARGET_MS, 'rule': 'raw adjacent rAF timestamp delta > 16.667 ms is a miss, with no rounding or quantization tolerance',
            'summary_fields_are_recomputed': True,
        },
        'errors': errors,
    }
    if app_check and not app_check['matches_summary']:
        report['errors'].append('external app digest does not match summary app_sha256')
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('result_dir', type=Path, help='directory containing live_timing.json and raw traces')
    parser.add_argument('--app', type=Path, help='external built HTML app to hash against summary app_sha256')
    parser.add_argument('--out', type=Path, help='write review JSON here; stdout if omitted')
    args = parser.parse_args()
    report = review(args.result_dir, args.app)
    rendered = json.dumps(report, indent=2) + '\n'
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(rendered)
    else:
        print(rendered, end='')
    if report['errors']:
        raise SystemExit(1)


if __name__ == '__main__':
    main()
