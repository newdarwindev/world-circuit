"""Independent files on file://. A smoke checks a visible change. The full course plays through."""
from journey import *

def play_start(page,f,mode):
    if mode=='portal-arcade':
        return portal(page,f)
    if mode=='game-mutation':
        f.locator('#action').click()
        expect(f.locator('#action')).to_contain_text('Launch')
        f.locator('#right').click()
        return {'action':f.locator('#action').inner_text(),'feedback':f.locator('#feedback').inner_text()}
    if mode=='perspective-break':
        button=f.get_by_role('button',name='Start two players')
        if button.count():
            button.click()
            if f.locator('#room').inner_text().strip()=='The Library Splice':
                for _ in range(2):
                    page.keyboard.press('d')
                    page.wait_for_timeout(42)
                expect(f.locator('#state')).to_contain_text('HOLD')
            page.keyboard.down("w")
            try:
                expect(f.locator('#state')).to_contain_text('SOLID',timeout=3500)
            finally:
                page.keyboard.up("w")
            return {'aligned':f.locator('#state').inner_text()}
        return room(f,0)
    if mode=='director-cut':
        return take(page,f)
    if mode=='zoo-shift':
        select_and_start(f,0,'Start shift')
        clock='#time'
    elif mode=='camera-tag':
        f.locator('#start').click()
        clock='#clock'
    elif mode=='world-anarchy':
        f.locator('#go').click()
        clock='#time'
    elif mode=='windowball':
        f.locator('#center').click()
        clock='#time'
    else:
        raise KeyError(mode)
    before=f.locator(clock).inner_text()
    expect(f.locator(clock)).not_to_have_text(before,timeout=10000)
    return {'started':before,'advanced':f.locator(clock).inner_text()}

def tour(cli,page,report):
    parent=cli.app.resolve().parent
    build=json.loads((parent/'build.json').read_text())
    report['scope']='Visible first actions' if cli.quick else 'Real independent file completions'
    for mode in cli.modes.split(','):
        report['active']=mode
        emit(cli.out/'standalone.json',report)
        file=parent/'Games'/(mode+'.html')
        digest=sha(file)
        assert digest==build['standalone'][mode]
        page.goto(file.as_uri()+('#full' if mode=='camera-tag' else ''))
        frame=page.main_frame
        expect(frame.locator('button:visible').first).to_be_visible()
        assert frame.evaluate("parent===window&&!window.WCBridge&&WCGame.view().game") == mode
        print('Independent play',mode,flush=True)
        facts=play_start(page,frame,mode) if cli.quick else PLAY[mode](page,frame)
        assert not report['errors'] and not report['console_errors']
        assert digest==sha(file)
        report['modes'].append(dict(mode=mode,sha256=digest,observed=facts))
        page.screenshot(path=cli.out/(mode+'.png'))
    report.pop('active')
    page.goto(cli.app.resolve().as_uri())
    assert snap(page)['badges']==[] and not snap(page)['history']

if __name__=='__main__':
    cli=inputs()
    with session(cli,'standalone') as (page,report):
        tour(cli,page,report)
