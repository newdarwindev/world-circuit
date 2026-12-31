#!/usr/bin/env python3
"""Natural-control Perspective Break qualification on an assembled World Circuit app."""
from __future__ import annotations
import argparse, hashlib, json, os, re, sys, time, traceback
from datetime import datetime, timezone
from pathlib import Path
from playwright.sync_api import expect, sync_playwright

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tests' / 'hub'))
from common import CHROME, fit


def stamp(): return datetime.now(timezone.utc).isoformat(timespec='milliseconds')
def digest(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def emit(path, data): path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
def roles(frame): return [frame.locator('#p0 b').inner_text(), frame.locator('#p1 b').inner_text()]
def angle_text(frame): return frame.locator('#stops').inner_text()
def angle(frame):
    match = re.search(r'(\d{1,3})°', angle_text(frame))
    if not match: raise AssertionError(('visible camera angle missing', angle_text(frame)))
    return int(match.group(1))
def wait_ms(page, ms=65): page.wait_for_timeout(ms)


def turn(page, frame, key, expected):
    page.keyboard.press(key)
    expect(frame.locator('#stops')).to_contain_text(f'{expected}°', timeout=1800)
    return angle_text(frame)


def align(page, frame, target, direction):
    """Rotate only with visible seat controls and confirm on the visible VIEW readout."""
    sequence=[]
    for _ in range(8):
        current=angle(frame)
        if current == target: return sequence
        if direction == 'clockwise': key='d' if roles(frame)[0] == 'Lens' else 'ArrowRight'
        else: key='a' if roles(frame)[0] == 'Lens' else 'ArrowLeft'
        next_angle=(current + (45 if direction=='clockwise' else -45)) % 360
        sequence.append({'key':key,'from':current,'to':next_angle,'readout':turn(page,frame,key,next_angle)})
    raise AssertionError(('camera did not reach target by visible controls',target,angle_text(frame),sequence))


def hold_primary(page, frame, role_name, ms=650):
    seat = roles(frame).index(role_name)
    key = 'w' if seat == 0 else 'ArrowUp'
    page.keyboard.down(key)
    try:
        page.wait_for_timeout(ms)
    finally:
        page.keyboard.up(key)
    expect(frame.locator('#state')).to_contain_text('SOLID', timeout=1800)
    return key


def walk(page, frame, role_name, steps=1):
    seat = roles(frame).index(role_name)
    key = 'd' if seat == 0 else 'ArrowRight'
    for _ in range(steps):
        page.keyboard.press(key)
        wait_ms(page)
    return key


def enter_game(page):
    card = page.locator('#venues article#perspective-break button').first
    expect(card).to_be_visible(timeout=8000)
    card.click()
    player = page.locator('#player')
    expect(player).to_be_visible(timeout=6000)
    frame = page.frame_locator('#player')
    expect(frame.get_by_role('button', name='Start two players', exact=True)).to_be_visible(timeout=7000)
    frame.get_by_role('button', name='Start two players', exact=True).click()
    expect(frame.locator('#modal')).to_be_hidden(timeout=3000)
    expect(frame.locator('#room')).to_have_text('The Library Splice')
    return frame


def run_path(page, report):
    frame = enter_game(page)
    first_roles=roles(frame)
    assert first_roles == ['Lens','Traveller'], first_roles
    assert angle(frame) == 0, angle_text(frame)

    # Exercise the longer alternate camera direction to reach the public target.
    initial_guide=frame.locator('#guide').inner_text()
    assert '90°' in initial_guide, initial_guide
    long_path=align(page,frame,90,'counterclockwise')
    assert len(long_path)==6 and angle(frame)==90, long_path
    expect(frame.locator('#guide')).to_contain_text('hold Primary',timeout=1500)
    hold_primary(page,frame,'Lens')
    traveller_key=walk(page,frame,'Traveller',1)
    expect(frame.locator('#guide')).to_contain_text('3 more times',timeout=2000)

    # Move the Lens away while the Traveller is on the bridge, let the visible
    # grace window expire, then use the ordinary Retry control.
    lens_seat=roles(frame).index('Lens')
    wrong_key='d' if lens_seat==0 else 'ArrowRight'
    wrong_angle=(angle(frame)+45)%360
    turn(page,frame,wrong_key,wrong_angle)
    expect(frame.locator('#state')).to_contain_text('GRACE',timeout=1800)
    grace_text=frame.locator('#guide').inner_text()
    expect(frame.locator('#guide')).to_contain_text('Back at last checkpoint',timeout=4500)
    assert 'checkpoint' in frame.locator('#guide').inner_text().lower()
    report['bridge_expiry']={
        'roles':first_roles,'alternate_camera_path':long_path,'target_angle':90,
        'traveller_control':traveller_key,'misalign_control':wrong_key,'misaligned_angle':wrong_angle,
        'grace_observed':grace_text,'checkpoint_recovery':frame.locator('#guide').inner_text(),
        'room':frame.locator('#room').inner_text(),'score_after_expiry':frame.locator('#score').inner_text()}
    page.screenshot(path=report['_out']/'01-bridge-expired.png')

    frame.locator('#retry').click()
    expect(frame.locator('#room')).to_have_text('The Library Splice')
    expect(frame.locator('#score')).to_have_text('0000')
    expect(frame.locator('#stops')).to_contain_text('0°')
    assert roles(frame)==first_roles, roles(frame)
    report['retry']={'room':frame.locator('#room').inner_text(),'roles':roles(frame),
                     'score':frame.locator('#score').inner_text(),'camera':angle_text(frame)}

    # Same visible target, now use the short clockwise path and clear the room.
    short_path=align(page,frame,90,'clockwise')
    assert len(short_path)==2, short_path
    hold_primary(page,frame,'Lens')
    walk(page,frame,'Traveller',4)
    expect(frame.locator('#modal')).to_be_visible(timeout=2500)
    expect(frame.locator('#headline')).to_have_text('Room clear!')
    swapped=roles(frame)
    assert swapped==['Traveller','Lens'], swapped
    report['room_one_clear']={'camera_path':short_path,'roles_before':first_roles,
                              'roles_after':swapped,'headline':frame.locator('#headline').inner_text(),
                              'score':frame.locator('#score').inner_text()}
    page.screenshot(path=report['_out']/'02-room-one-clear.png')

    frame.get_by_role('button',name='Next room',exact=True).click()
    expect(frame.locator('#room')).to_have_text('The Hanging Stair')
    assert roles(frame)==['Traveller','Lens'], roles(frame)
    assert angle(frame)==0, angle_text(frame)
    # Seat 0 is now Traveller: its D press must not rotate the camera. Seat 1
    # is Lens: the arrow key must change the visible angle.
    page.keyboard.press('d')
    wait_ms(page)
    no_rotate=angle(frame)
    assert no_rotate==0, ('traveller input altered lens view',angle_text(frame))
    lens_turn=turn(page,frame,'ArrowRight',45)
    assert angle(frame)==45, lens_turn
    report['seat_separation']={'roles':roles(frame),'seat0_traveller_key':'d',
                               'angle_after_seat0_key':no_rotate,'seat1_lens_key':'ArrowRight',
                               'angle_after_seat1_key':angle_text(frame)}
    hold_primary(page,frame,'Lens')
    expect(frame.locator('#state')).to_contain_text('SOLID')
    frame.locator('#pause').click()
    expect(frame.locator('#headline')).to_have_text('Game paused')
    expect(frame.locator('#detail')).to_contain_text('checkpoint and current bridge are frozen')
    frozen_chapter=frame.locator('#chapter').inner_text()
    page.screenshot(path=report['_out']/'03-paused-bridge.png')
    page.wait_for_timeout(1250)
    assert frame.locator('#chapter').inner_text()==frozen_chapter, 'visible room timer changed while paused'
    frame.get_by_role('button',name='Resume',exact=True).click()
    expect(frame.locator('#modal')).to_be_hidden(timeout=1500)
    assert angle(frame)==45 and roles(frame)==['Traveller','Lens']
    walk(page,frame,'Traveller',4)
    expect(frame.locator('#modal')).to_be_visible(timeout=2500)
    expect(frame.locator('#headline')).to_have_text('Room clear!')
    report['pause_resume']={'paused_copy':'Your checkpoint and current bridge are frozen.',
                            'chapter_frozen':frozen_chapter,'roles_after_resume':roles(frame),
                            'camera_after_resume':angle_text(frame),
                            'room_two_clear':frame.locator('#headline').inner_text(),
                            'score':frame.locator('#score').inner_text()}
    page.screenshot(path=report['_out']/'04-room-two-clear.png')
    report.pop('_out',None)


def main():
    os.umask(0o077)
    ap=argparse.ArgumentParser()
    ap.add_argument('--app',required=True,type=Path)
    ap.add_argument('--out',required=True,type=Path)
    ap.add_argument('--width',type=int,default=1350)
    ap.add_argument('--height',type=int,default=940)
    cli=ap.parse_args()
    app=cli.app.resolve(); out=cli.out.resolve(); out.mkdir(parents=True,exist_ok=True)
    report={'started':stamp(),'candidate':str(app),'app_sha256':digest(app),'status':'INCOMPLETE',
            'scope':'Offline stock Chrome, ordinary keyboard/buttons, visible UI text and screenshots only. No game state, clock, storage or action injection.',
            'browser':None,'geometry':None,'requests':0,'page_errors':[],'console_errors':[]}
    report['_out']=out
    path=out/'results.json'
    if path.exists(): raise FileExistsError(path)
    emit(path,{k:v for k,v in report.items() if k!='_out'})
    try:
        with sync_playwright() as pw:
            browser=pw.chromium.launch(executable_path=CHROME,headless=True)
            report['browser']=browser.version
            context=browser.new_context(viewport={'width':cli.width,'height':cli.height},has_touch=False,
                                        offline=True,reduced_motion='reduce')
            page=context.new_page(); page.set_default_timeout(6500)
            page.on('pageerror',lambda error:report['page_errors'].append(str(error)[:300]))
            page.on('console',lambda msg:report['console_errors'].append(msg.text[:300]) if msg.type=='error' else None)
            context.on('request',lambda req:report.__setitem__('requests',report['requests']+1)
                       if req.url.startswith(('http:','https:')) else None)
            report['geometry']=fit(page,cli.width,cli.height)
            page.goto(app.as_uri(),wait_until='load')
            expect(page.locator('#venues')).to_be_visible(timeout=8000)
            page.screenshot(path=out/'00-hub.png')
            run_path(page,report)
            assert digest(app)==report['app_sha256'],'app file changed during run'
            assert report['requests']==0 and not report['page_errors'] and not report['console_errors'], report
            report['status']='PASS'
            context.close(); browser.close()
    except BaseException as error:
        report['failure']=str(error)[:700]
        report['trace']=''.join(traceback.format_tb(error.__traceback__))[-1000:]
        try:
            if 'page' in locals(): page.screenshot(path=out/'error.png',timeout=2500)
        except Exception: pass
        report['ended']=stamp(); report.pop('_out',None); emit(path,report)
        print(json.dumps(report,indent=2),flush=True)
        raise
    report['ended']=stamp(); report.pop('_out',None); emit(path,report)
    print(json.dumps(report,indent=2),flush=True)
    return 0 if report['status']=='PASS' else 1

if __name__=='__main__': raise SystemExit(main())
