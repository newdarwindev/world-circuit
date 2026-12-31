"""Real iframe controls, paused clock, restart, return and focus at the supplied CSS size."""
from common import *

cli=inputs()
with session(cli,"navigation") as (page,r):
    assert page.locator("#venues article").count()==8 and snap(page)['resultCount']==0
    page.screenshot(path=cli.out/"hub.png",full_page=True)
    for mode in cli.modes.split(","):
        print("Entering",mode,flush=True)
        fr=enter(page,mode)
        assert fr.evaluate("document.documentElement.dataset.wcGame")==mode
        fr.wait_for_function("WCGame.tick>2")
        v=fr.evaluate("WCGame.view()")
        assert v["game"]==mode
        page.screenshot(path=cli.out/(mode+".png"))
        page.locator("#freeze").click()
        fr.wait_for_function("WCGame.paused")
        tick=fr.evaluate("WCGame.tick")
        page.wait_for_timeout(135)
        assert tick==fr.evaluate("WCGame.tick")
        page.locator("#resume").click()
        fr.wait_for_function("t=>WCGame.tick>t",arg=tick)
        before=fr.evaluate("WCConfig.serial")
        page.locator("#restart").click()
        wait(page,lambda s:s["frameReady"])
        fr=child(page)
        assert fr.evaluate("WCConfig.serial")>before
        expect(fr.locator("button:visible").first).to_be_visible()
        leave(page,mode)
        assert snap(page)["resultCount"]==0
        r['modes'].append(dict(game=mode,paused_tick=tick,opened=v,restarted=True,returned=True))
        assert not r['errors'],r['errors']
    assert not snap(page)['badges']
