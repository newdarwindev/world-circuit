"""Approved local copy of the RC1 QA window-fit helper.

Copied from `the original local QA kit`
for source-kit portability. It enlarges only the isolated test Chrome window so
headless pointer input reaches the same CSS viewport used by the case.
"""


def fit_window(context, page, width, height):
    session = context.new_cdp_session(page)
    win = session.send("Browser.getWindowForTarget")
    bounds = win["bounds"]
    session.send("Browser.setWindowBounds", {
        "windowId": win["windowId"],
        "bounds": {"width": max(width, bounds["width"]), "height": height + 170},
    })
    page.wait_for_timeout(160)
    page.evaluate("() => new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve())))")
    after = session.send("Browser.getWindowForTarget")["bounds"]
    assert after["height"] >= height + 150, after
    session.detach()
    return {"originalHeight": bounds["height"], "nativeHeight": after["height"], "targetContent": [width, height]}
