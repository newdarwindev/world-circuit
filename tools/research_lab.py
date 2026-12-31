"""Build the self-contained, read-only Stage E evidence viewer with Python 3."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LAB = ROOT / 'research/lab'


def read(path):
    return json.loads((ROOT / path).read_text(encoding='utf8'))


def data():
    full = ROOT / 'research/qualification/circuit/panorama.json'
    study = read(full)
    plan = read('research/qualification/circuit/plan.json')
    mimic = read('research/qualification/mimic/report.json')
    modes = read('research/bots/GAME-ONLY-RESULTS.json')
    catalog = read('src/hub/catalog.json')
    assert len(catalog) == 8
    assert len(study['routes']) == 3 * len(plan['seeds']) == 24
    assert study['id'] == plan['id']
    for policy in study['summary']:
        rows = [r for r in study['routes'] if r['policy'] == policy['policy']]
        assert [r['seed'] for r in rows] == plan['seeds']
        assert sum(r['wins'] for r in rows) == policy['stopsWon']
        assert all(len(r['stages']) == 8 for r in rows)
        assert policy['replays'] == 64 and policy['illegal'] == policy['caps'] == 0
    keys = ('game','variant','policy','episodes','wins','draws','losses','meanActualReward',
            'rewardUnit','trainingBudget','heldOutCoverage','checkpointEfficiency')
    games = [{k: e[k] for k in keys} for e in modes['gamePolicyRows']]
    assert len(games) == 27
    routes = []
    for r in study['routes']:
        stops = {s['mode']: {k: s[k] for k in (
            'outcome', 'score', 'reward', 'decisions', 'transfers', 'actionDigest',
            'observationDigest', 'replayMatched')} for s in r['stages']}
        routes.append(dict(seed=r['seed'], policy=r['policy'], wins=r['wins'], stops=stops))
    return dict(study=study['id'], digest=hashlib.sha256(full.read_bytes()).hexdigest(),
                summary=study['summary'], seeds=plan['seeds'], routes=routes,
                env=plan['environments'], games=games, mimic=mimic['results']['summary'],
                training=mimic['learningBudget'], dev=mimic['results']['development'],
                catalog=[dict(id=g['mode_id'], title=g['title']) for g in catalog])


def build():
    raw = json.dumps(data(), ensure_ascii=False, separators=(',', ':'), allow_nan=False)
    text = (LAB / 'index.html').read_text(encoding='utf8')
    for marker, value in [('STYLE', (LAB / 'style.css').read_text()),
                          ('ART', (ROOT / 'src/art/venues.js').read_text()),
                          ('DATA', raw.replace('<', '\\u003c')),
                          ('VIEW', (LAB / 'view.js').read_text())]:
        token = '<!--' + marker + '-->'
        assert text.count(token) == 1
        text = text.replace(token, value)
    return text.encode('utf8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    payload = build()
    if args.check:
        if args.output.read_bytes() != payload:
            raise SystemExit('Viewer differs from source and studies')
    else:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with args.output.open('xb') as dest:
            dest.write(payload)
    print(hashlib.sha256(payload).hexdigest(), len(payload), 'bytes')
