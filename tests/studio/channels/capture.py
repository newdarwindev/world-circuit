import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[3]
HTML = Path(__file__).resolve().parent / 'fixture.html'
SOURCE = ROOT / 'src' / 'studio' / 'channels.js'
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
GAMES = [f'G{i:02d}' for i in range(1, 9)]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', type=Path, required=True)
    cli = parser.parse_args()
    out = cli.out.resolve()
    if out.exists() and any(out.iterdir()):
        raise FileExistsError(out)
    out.mkdir(parents=True, exist_ok=True)
    report = {'started_utc': datetime.now(timezone.utc).isoformat(), 'html': str(HTML),
              'html_sha256': hashlib.sha256(HTML.read_bytes()).hexdigest(),
              'source': str(SOURCE), 'source_sha256': hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
              'games': GAMES, 'external_requests': [], 'page_errors': [], 'screenshots': []}
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=CHROME, headless=True)
        report['browser_version'] = browser.version
        ctx = browser.new_context(viewport={'width': 1000, 'height': 700}, offline=True,
                                  device_scale_factor=1, reduced_motion='no-preference')
        page = ctx.new_page()
        page.on('pageerror', lambda err: report['page_errors'].append(str(err)))
        page.on('request', lambda req: report['external_requests'].append(req.url)
                if req.url.startswith(('http:', 'https:')) else None)
        page.goto(HTML.as_uri(), wait_until='load')
        page.wait_for_function('window.WCChannels && window.preview')
        assert page.evaluate('Object.isFrozen(WCChannels) && Object.isFrozen(WCChannels.pages)')
        assert page.evaluate('Object.isFrozen(WCChannels.initial())')
        page.evaluate("preview.state = WCChannels.initial(); preview.render(1, 'G08', {stage:'marquee studio stage'});")
        page.locator('#channel').screenshot(path=str(out / 'wire.png'))
        report['screenshots'].append('wire.png')
        base = page.evaluate('preview.state')

        # Every engine palette gets a crisp full-frame capture at its native texture size.
        for game in GAMES:
            page.evaluate('(game) => preview.render(2.25, game, {stage:`${game} arena`}, false)', game)
            name = f'{game.lower()}-wire.png'
            page.locator('#channel').screenshot(path=str(out / name))
            report['screenshots'].append(name)

        # Exercise all pages with real browser clicks translated to normalized UVs.
        canvas = page.locator('#channel')
        for i, title in enumerate(['Orbit Atlas', 'Weather Deck', 'Scoreboard', 'Circuit Wire']):
            box = canvas.bounding_box()
            tab_index = i + 1 if i < 3 else 0
            tab_x = 172 / 640 + (tab_index + .5) * (115 / 640)
            canvas.click(position={'x': box['width'] * tab_x, 'y': box['height'] * .136})
            state = page.evaluate('preview.state')
            assert state['page'] == ['wire', 'atlas', 'weather', 'scores'][i + 1 if i < 3 else 0], state
            page.evaluate("preview.render(3.2, 'G07', {name:'Folding sky bridge'}, false)")
            filename = f'page-{i + 1}-{title.lower().replace(" ", "-")}.png'
            canvas.screenshot(path=str(out / filename))
            report['screenshots'].append(filename)
        # A station click selects the nearest map stop and accessible text follows.
        page.evaluate("preview.state = WCChannels.step(preview.state, {type:'page', id:'atlas'}); preview.render(4, 'G07', null, false)")
        box = canvas.bounding_box()
        canvas.click(position={'x': box['width'] * (474 / 640), 'y': box['height'] * (249 / 360)})
        map_text = page.evaluate('WCChannels.text(preview.state)')
        assert 'Selected route:' in map_text and page.evaluate('preview.state.revision') > base['revision']
        canvas.click(position={'x': box['width'] * (533 / 640), 'y': box['height'] * (330 / 360)})
        assert page.evaluate('preview.state.pinned') == page.evaluate('preview.state.route')
        assert 'Pinned route:' in page.evaluate('WCChannels.text(preview.state)')
        page.locator('#channel').screenshot(path=str(out / 'atlas-route-pinned.png'))
        report['screenshots'].append('atlas-route-pinned.png')

        # Each visible call to action changes a local state; arrows work without mouse input.
        page.evaluate("preview.state = WCChannels.step(preview.state, {type:'page', id:'weather'}); preview.render(5, 'G08')")
        before_weather = page.evaluate('preview.state.outlook')
        box = canvas.bounding_box()
        canvas.click(position={'x': box['width'] * (533 / 640), 'y': box['height'] * (330 / 360)})
        assert page.evaluate('preview.state.outlook') != before_weather
        page.keyboard.press('ArrowRight')
        page.evaluate("preview.render(6, 'G08', null, true)")
        assert page.evaluate('preview.state.page') == 'scores'
        page.locator('#channel').screenshot(path=str(out / 'scores-reduced-motion.png'))
        report['screenshots'].append('scores-reduced-motion.png')
        page.evaluate("preview.state = WCChannels.step(preview.state, {type:'back'}); preview.render(7, 'G02', {stage:'parcel depot'}, true)")
        assert page.evaluate('WCChannels.text(preview.state)')
        assert not report['external_requests'] and not report['page_errors'], report
        report['status'] = 'PASS'
        report['finished_utc'] = datetime.now(timezone.utc).isoformat()
        (out / 'report.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
        browser.close()
    print('WCChannels browser palette / interaction capture: PASS')


if __name__ == '__main__':
    main()
