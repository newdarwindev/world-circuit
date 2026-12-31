"""Offline headless Chrome check with visible inputs and the real game clock."""
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import re
import tempfile
import time

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / 'src/games/director-cut/index.html'
STUDIO = ROOT / 'src/studio/studio.js'
OUT = Path(__file__).resolve().parent / 'browser-natural-run4.json'
CHROME = os.environ.get('CHROMIUM', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome')
ACTIONS = ('Bow', 'Hop', 'Wave', 'Gasp', 'Grin', 'Cut')

def wait_until(page, pred, timeout=6000, label='visible state'):
    deadline = time.monotonic() + timeout / 1000
    while time.monotonic() < deadline:
        if pred():
            return
        page.wait_for_timeout(35)
    raise AssertionError(f'timed out waiting for {label}; hint={page.locator("#hint").text_content()!r}; cue={page.locator("#cue").text_content()!r}')

def fit_window(context, page, width, height):
    session = context.new_cdp_session(page)
    window = session.send('Browser.getWindowForTarget')
    before = window['bounds']
    session.send('Browser.setWindowBounds', {
        'windowId': window['windowId'],
        'bounds': {'width': max(width, before['width']), 'height': height + 170},
    })
    page.wait_for_timeout(160)
    after = session.send('Browser.getWindowForTarget')['bounds']
    assert after['height'] >= height + 150, after
    session.detach()
    return {'native_before': before, 'native_fitted': after, 'content': [width, height]}

def needle_percent(page):
    inline = page.locator('#needle').get_attribute('style') or ''
    match = re.search(r'left:\s*calc\(([0-9.]+)%', inline)
    return float(match.group(1)) if match else None

def center_needle(page):
    wait_until(page, lambda: (needle_percent(page) is not None and 42 <= needle_percent(page) <= 58), 1800, 'needle center window (42–58%)')

def main():
    original = APP.read_bytes()
    app_hash = sha256(original).hexdigest()
    page_html = original.decode('utf-8')
    marker = '<script>/* WC_BRIDGE */</script>'
    observer = """<script>
/* WC_BRIDGE */
window.WCBridge={calls:[],log(){document.documentElement.setAttribute('data-wcbridge',JSON.stringify(this.calls))},begin(){this.calls.push(['begin']);this.log()},finish(record){this.calls.push(['finish',record]);this.log()},abandon(){this.calls.push(['abandon']);this.log()}};
</script>"""
    studio = '<script>\n' + STUDIO.read_text(encoding='utf-8') + '\n</script>'
    if page_html.count(marker) != 1:
        raise AssertionError('expected one WC_BRIDGE host marker')
    page_html = page_html.replace(marker, observer + '\n' + studio, 1)
    result = {
        'test': 'g08-natural-quick-scene-replay',
        'source_sha256': app_hash,
        'browser_page_sha256_with_local_host_and_studio': sha256(page_html.encode()).hexdigest(),
        'scope': 'offline headless Chrome; viewport 390x844; ordinary visible controls; real requestAnimationFrame clock',
        'network_requests': 0,
        'page_errors': [],
    }
    with tempfile.TemporaryDirectory(prefix='g08-browser-', dir=Path(__file__).resolve().parent) as temp:
        page_file = Path(temp) / 'directors-cut.html'
        page_file.write_text(page_html, encoding='utf-8')
        with sync_playwright() as pw:
            browser = pw.chromium.launch(executable_path=CHROME, headless=True)
            ctx = browser.new_context(offline=True, viewport={'width': 390, 'height': 844}, reduced_motion='no-preference')
            page = ctx.new_page()
            page.set_default_timeout(7000)
            page.on('pageerror', lambda err: result['page_errors'].append(str(err)[:180]))
            page.on('request', lambda req: result.__setitem__('network_requests', result['network_requests'] + int(req.url.startswith(('http:', 'https:')))))
            result['browser_version'] = browser.version
            result['bounds'] = fit_window(ctx, page, 390, 844)
            page.goto(page_file.as_uri(), wait_until='load')
            assert page.locator('#title').text_content() == 'The surprise guest'
            assert page.locator('#studioToggle').is_visible(), 'local optional renderer should expose 3D choice'
            page.screenshot(path=str(Path(__file__).resolve().parent / 'stage-2d-mobile-run4.png'))
            page.locator('#studioToggle').click()
            assert page.locator('#studioCanvas').is_visible()
            assert page.locator('#studioToggle').get_attribute('aria-pressed') == 'true'
            page.wait_for_timeout(120)
            page.screenshot(path=str(Path(__file__).resolve().parent / 'stage-3d-mobile-run4.png'))
            page.get_by_role('button', name='Start scene').click()
            wait_until(page, lambda: page.locator('#hint').text_content() == 'Cue 1 / 6', label='first timed cue')
            observed = []
            for i in range(6):
                wait_until(page, lambda i=i: page.locator('#hint').text_content() == f'Cue {i+1} / 6', label=f'cue {i+1}')
                visible_cue = page.locator('#cue').text_content()
                action = visible_cue.split(' · ')[-1]
                assert action in ACTIONS, visible_cue
                observed.append(action)
                center_needle(page)
                pad = page.locator('.pad').nth(ACTIONS.index(action))
                pad.scroll_into_view_if_needed()
                pad.click()
                if i < 5:
                    wait_until(page, lambda i=i: page.locator('#hint').text_content() == f'Cue {i+2} / 6', label=f'cue {i+2} transition')
            wait_until(page, lambda: page.locator('#cue').text_content() == 'Perfect take!', label='scene result')
            assert observed == ['Gasp', 'Wave', 'Cut', 'Bow', 'Hop', 'Grin'], observed
            calls = json.loads(page.locator('html').get_attribute('data-wcbridge'))
            assert [call[0] for call in calls] == ['begin', 'finish'], calls
            assert calls[1][1] == {'outcome': 'win', 'score': [600, 0], 'assisted': False}, calls
            page.screenshot(path=str(Path(__file__).resolve().parent / 'scene-result-mobile-run4.png'))

            page.get_by_role('button', name='Replay').click()
            replay_story = []
            for i in range(6):
                wait_until(page, lambda i=i: page.locator('#hint').text_content() == f'Replay {i+1} / 6', label=f'replay frame {i+1}')
                assert page.locator('#beats .active').count() == 1
                replay_story.append(page.locator('#takeCard small').text_content())
                page.wait_for_timeout(1010)
            wait_until(page, lambda: page.locator('#hint').text_content() == 'Take complete', label='replay end')
            assert len(json.loads(page.locator('html').get_attribute('data-wcbridge'))) == 2
            page.locator('#studioToggle').click()
            assert page.locator('#studioCanvas').is_hidden()
            assert page.locator('#studioToggle').get_attribute('aria-pressed') == 'false'
            page.set_viewport_size({'width': 360, 'height': 720})
            boxes = [page.locator('.pad').nth(i).bounding_box() for i in range(6)]
            shell = page.locator('main').bounding_box()
            stage = page.locator('#stage').bounding_box()
            assert shell and shell['x'] >= 0 and shell['x'] + shell['width'] <= 360, shell
            assert stage and stage['x'] >= 0 and stage['x'] + stage['width'] <= 360, stage
            assert all(b and b['x'] >= 0 and b['x'] + b['width'] <= 360 for b in boxes), boxes
            assert page.locator('#stage').is_visible() and page.locator('#beats .beat').count() == 6
            page.screenshot(path=str(Path(__file__).resolve().parent / 'scene-replay-compact-run4.png'))
            result['cue_actions'] = observed
            result['replay_story'] = replay_story
            result['bridge_calls'] = calls
            result['compact_pad_bounds'] = boxes
            result['compact_shell_bounds'] = shell
            result['compact_stage_bounds'] = stage
            assert result['network_requests'] == 0, result
            assert not result['page_errors'], result
            assert sha256(APP.read_bytes()).hexdigest() == app_hash, 'source changed during browser run'
            result['status'] = 'PASS'
            result['finished_utc'] = datetime.now(timezone.utc).isoformat()
            OUT.write_text(json.dumps(result, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
            print('G08 natural Chrome quick scene + replay + optional 3D canvas + compact controls: PASS')
            ctx.close()
            browser.close()

if __name__ == '__main__':
    main()
