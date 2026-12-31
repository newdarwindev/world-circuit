#!/usr/bin/env python3
"""Capture eight-second, silent Theora highlights from visible RC6 game play.

The browser is launched offline. All game entry and play actions are real
visible controls or keyboard input; only rendered app frames are encoded.
Invoke through tools/browser_slot.py so this remains one-at-a-time work.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import time

from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[3]
APP = ROOT / 'native/bridge/World-Circuit.html'
OUT = ROOT / 'native/project/highlights'
WORK = ROOT / 'private/dec31/atelier/highlights'
CHROME = os.environ.get('CHROMIUM', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
MODES = ('portal-arcade', 'zoo-shift', 'game-mutation', 'camera-tag',
         'world-anarchy', 'windowball', 'perspective-break', 'director-cut')
FPS, FRAMES, WIDTH, HEIGHT = 24, 192, 1280, 720


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def compile_writer() -> Path:
    workbin = WORK / 'silent-reel'
    flags = shlex.split(subprocess.check_output(
        ['pkg-config', '--cflags', '--libs', 'theoraenc', 'ogg'], text=True))
    subprocess.run(['cc', '-O2', str(ROOT / 'native/tools/silent_reel.c'),
                    *flags, '-o', str(workbin)], check=True)
    return workbin


def frame(page, out: Path, duration=8):
    """Save evenly paced compositor frames from a CDP app-only screencast."""
    cdp = page.context.new_cdp_session(page)
    latest = {'data': None, 'number': 0}

    def on_frame(event):
        latest['data'] = event['data']
        latest['number'] = event['sessionId']
        try:
            cdp.send('Page.screencastFrameAck', {'sessionId': event['sessionId']})
        except Exception:
            pass

    cdp.on('Page.screencastFrame', on_frame)
    cdp.send('Page.startScreencast', {'format': 'jpeg', 'quality': 88,
              'maxWidth': WIDTH, 'maxHeight': HEIGHT, 'everyNthFrame': 1})
    frame_no = 0
    previous = None
    started_at = time.monotonic()
    try:
        while frame_no < FRAMES:
            if latest['data'] is None:
                page.wait_for_timeout(8)
                continue
            target = started_at + frame_no / FPS
            remain = target - time.monotonic()
            if remain > 0:
                page.wait_for_timeout(min(10, max(1, int(remain * 1000))))
                continue
            data = latest['data']
            # The browser may not paint on a quiet game tick; preserve the last
            # app frame while keeping an exact 24 fps, eight-second container.
            if data != previous:
                previous = data
            (out / f'frame-{frame_no:04d}.jpg').write_bytes(base64.b64decode(previous))
            frame_no += 1
            if time.monotonic() > started_at + duration + 1.0:
                raise TimeoutError(f'screencast exceeded {duration}s before {FRAMES} frames')
    finally:
        cdp.send('Page.stopScreencast')
        cdp.detach()
    return {'frames': frame_no, 'duration_seconds': duration, 'width': WIDTH, 'height': HEIGHT,
            'fps': FPS, 'capture': 'Page.startScreencast JPEG; app viewport only'}


def encode(out: Path, writer: Path, destination: Path):
    pattern = str(out / 'frame-%04d.jpg')
    ff = subprocess.Popen(['ffmpeg', '-v', 'error', '-threads', '2', '-framerate', str(FPS),
                           '-start_number', '0', '-i', pattern, '-frames:v', str(FRAMES),
                           '-vf', f'scale={WIDTH}:{HEIGHT}:flags=lanczos,format=yuv420p',
                           '-f', 'rawvideo', '-pix_fmt', 'yuv420p', '-'],
                          stdout=subprocess.PIPE)
    assert ff.stdout is not None
    with destination.open('wb') as target:
        enc = subprocess.Popen([str(writer)], stdin=ff.stdout, stdout=target)
        ff.stdout.close()
        enc_code = enc.wait()
    ff_code = ff.wait()
    if enc_code or ff_code:
        raise RuntimeError(f'encode failed: ffmpeg={ff_code}, Theora={enc_code}')
    info = json.loads(subprocess.check_output([
        'ffprobe', '-v', 'error', '-count_frames', '-show_entries',
        'stream=codec_type,codec_name,r_frame_rate,nb_read_frames,width,height,duration',
        '-of', 'json', str(destination)]))['streams']
    assert len(info) == 1 and info[0]['codec_name'] == 'theora', info
    assert (int(info[0]['width']), int(info[0]['height']), info[0]['r_frame_rate'],
            float(info[0]['duration'])) == (WIDTH, HEIGHT, '24/1', 8.0), info
    return info[0]


def enter(page, mode):
    page.locator(f'#venues article#{mode} button').first.click()
    expect(page.locator('#player')).to_be_visible()
    page.wait_for_function("m=>wcSnapshot().activeMode===m&&wcSnapshot().frameReady", arg=mode, timeout=12000)
    host = page.locator('#player').element_handle()
    frame = host.content_frame()
    assert frame is not None
    return frame


def fit_browser_window(page):
    """Match the project qualification window's usable inner viewport."""
    cdp = page.context.new_cdp_session(page)
    win = cdp.send('Browser.getWindowForTarget')
    cdp.send('Browser.setWindowBounds', {'windowId': win['windowId'],
              'bounds': {'width': max(WIDTH, win['bounds']['width']), 'height': HEIGHT + 170}})
    page.set_viewport_size({'width': WIDTH, 'height': HEIGHT})
    cdp.detach()
    assert page.evaluate('[innerWidth,innerHeight]') == [WIDTH, HEIGHT]


def run_action(mode, page, game):
    """Open a live round and establish a visible action before capture."""
    action = []
    if mode == 'windowball':
        page.wait_for_timeout(600)
        game.locator('#mode').press('2')
        expect(game.locator('#mode')).to_have_value('two')
        game.locator('#center').click()
        expect(game.locator('#cover')).to_be_hidden()
        if not game.locator('#center').inner_text().startswith('Pause'):
            box = game.locator('#center').bounding_box()
            if box:
                page.mouse.click(box['x'] + box['width'] / 2,
                                 box['y'] + box['height'] / 2)
        expect(game.locator('#center')).to_contain_text('Pause', timeout=2500)
        # Serve each paddle using the actual court buttons, then begin a rally.
        game.get_by_role('button', name='Cat up').click()
        game.get_by_role('button', name='Owl up').click()
        page.keyboard.down('ArrowUp')
        action = ['visible mode selector 2-player', 'click Start', 'Cat up', 'Owl up', 'hold ArrowUp']
    elif mode == 'camera-tag':
        game.locator('[data-value="duo"]').press('Enter')
        game.locator('#start').press('Enter')
        expect(game.locator('#live')).to_be_visible()
        before = game.locator('#clock').inner_text()
        page.keyboard.down('j')
        page.keyboard.down('w')
        expect(game.locator('#clock')).not_to_have_text(before, timeout=8000)
        page.wait_for_timeout(180)
        page.keyboard.up('w')
        page.keyboard.down('d')
        page.wait_for_timeout(180)
        action = ['choose duo', 'Enter Start', 'hold J+W then J+D']
    elif mode == 'portal-arcade':
        for label in ['Call a vote →', 'A · Admit', 'Count now', 'Play cabinet']:
            game.get_by_role('button', name=label, exact=True).click()
            action.append('click ' + label)
        game.get_by_role('button', name='Hop', exact=True).click()
        action.append('Hop with game button')
    elif mode == 'zoo-shift':
        game.locator('#cards button[data-mode="0"]').click()
        game.locator('#actions button').filter(has_text='Start shift').click()
        pick = game.locator('#arena button.pick').first
        pick.wait_for(state='visible')
        pick.click()
        action = ['Start shift', 'choose visible parcel']
    elif mode == 'game-mutation':
        game.locator('#action').click()
        expect(game.locator('#action')).to_contain_text('Launch')
        game.locator('#action').click()
        action = ['enter action', 'click Launch']
    elif mode == 'world-anarchy':
        game.locator('#go').click()
        expect(game.locator('#track')).to_be_visible()
        page.keyboard.down('ArrowRight')
        page.keyboard.press('ArrowUp')
        action = ['click Go', 'hold ArrowRight', 'ArrowUp jump']
    elif mode == 'perspective-break':
        start = game.get_by_role('button', name='Start two players')
        if start.count():
            start.click()
        page.keyboard.down('w')
        page.wait_for_timeout(120)
        page.keyboard.up('w')
        page.keyboard.down('d')
        page.wait_for_timeout(120)
        action = ['Start two players if offered', 'W then D movement']
    elif mode == 'director-cut':
        game.locator('#go').click()
        action = ['click Watch Ollo']
    else:
        raise ValueError(mode)
    return action


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument('--modes', default=','.join(MODES))
    parser.add_argument('--app', type=Path, default=APP)
    parser.add_argument('--out', type=Path, default=OUT)
    parser.add_argument('--scratch', type=Path, default=WORK)
    args = parser.parse_args()
    app, dest_root, scratch = args.app.resolve(), args.out.resolve(), args.scratch.resolve()
    modes = args.modes.split(',')
    if len(set(modes)) != len(modes) or any(x not in MODES for x in modes):
        raise ValueError('modes must be unique ids from the RC6 catalog')
    assert sha(app) == '7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e'
    assert sha(ROOT / 'releases/E-RC6/World-Circuit.html') == sha(app)
    dest_root.mkdir(parents=True, exist_ok=True)
    scratch.mkdir(parents=True, exist_ok=True)
    writer = compile_writer()
    index_path = dest_root / 'index.json'
    index = {'app': str(app.relative_to(ROOT)), 'source_sha256': sha(app),
             'capture': {'fps': FPS, 'frames': FRAMES, 'width': WIDTH, 'height': HEIGHT,
                         'codec': 'Theora', 'container': 'Ogg', 'audio': False}, 'modes': []}
    if index_path.exists():
        index = json.loads(index_path.read_text())
        assert index.get('source_sha256') == sha(app)
    existing = {row['mode_id']: row for row in index['modes']}
    for mode, row in existing.items():
        clip = dest_root / row['file']
        assert row['source_sha256'] == sha(app) and clip.is_file() and sha(clip) == row['sha256'], mode
    pending = [mode for mode in modes if mode not in existing]
    if not pending:
        print('Verified existing highlights:', ', '.join(modes), flush=True)
        return
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        context = browser.new_context(viewport={'width': WIDTH, 'height': HEIGHT},
                                      device_scale_factor=1, offline=True)
        page = context.new_page()
        fit_browser_window(page)
        page.set_default_timeout(8000)
        page.goto(app.as_uri())
        page.wait_for_timeout(100)
        for mode in pending:
            print('Entering', mode, flush=True)
            game = enter(page, mode)
            controls = run_action(mode, page, game)
            observed = (game.locator('body').inner_text() or '').strip()[:350]
            clip_dir = scratch / mode
            clip_dir.mkdir(parents=True, exist_ok=True)
            destination = dest_root / (mode + '.ogv')
            if destination.exists():
                raise FileExistsError(destination)
            timing = frame(page, clip_dir)
            stream = encode(clip_dir, writer, destination)
            row = {'mode_id': mode, 'file': destination.name, 'sha256': sha(destination),
                   'source_sha256': sha(app), 'activity': observed, 'scripted_actions': controls,
                   'excerpt': '8-second window beginning after the listed visible game actions',
                   'timing': timing, 'stream': stream}
            index['modes'].append(row)
            index['modes'].sort(key=lambda item: MODES.index(item['mode_id']))
            index_path.write_text(json.dumps(index, indent=2) + '\n', encoding='utf-8')
            print(mode, row['sha256'], stream['nb_read_frames'], flush=True)
            for key in ('ArrowUp', 'ArrowRight', 'w', 'd', 'j', 'Space'):
                try:
                    page.keyboard.up(key)
                except Exception:
                    pass
            page.locator('#leave').click()
            page.wait_for_function('()=>wcSnapshot().activeMode===null', timeout=8000)
        context.close()
        browser.close()
    assert sha(app) == index['source_sha256']
    print('Captured', len(index['modes']), 'highlight(s)', flush=True)


if __name__ == '__main__':
    main()
