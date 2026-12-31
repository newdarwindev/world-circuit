"""Check whether the mobile initial canvas mismatch is time-varying."""
import hashlib, importlib.util, json, time
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[3]
spec=importlib.util.spec_from_file_location("wc_benchmark_pinned",ROOT/"tests/performance/benchmark.py")
bench=importlib.util.module_from_spec(spec);spec.loader.exec_module(bench)

def check(browser,path,tag):
    ctx=browser.new_context(offline=True,viewport={"width":360,"height":640},device_scale_factor=2,has_touch=True,reduced_motion="reduce")
    page=ctx.new_page();bench.fitted_window(ctx,page,360,640);page.goto(path.as_uri(),wait_until="load")
    page.get_by_role("button",name="Play Portal Arcade").click();page.locator("#player").wait_for(state="visible")
    frame=page.locator("#player").element_handle().content_frame();frame.get_by_role("button",name="Quiet Circuit").click()
    frame.get_by_role("button",name="Practice").first.click();frame.wait_for_function("document.querySelector('#mode')?.textContent==='Practice'")
    frame.wait_for_timeout(3000);canvas=frame.locator("#game")
    hashes=[]
    for _ in range(5):
        hashes.append(hashlib.sha256(canvas.screenshot()).hexdigest());page.wait_for_timeout(200)
    result={"tag":tag,"app_sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"initial_accessible_state":frame.evaluate("[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')"),"canvas_hashes":hashes,"stable_across_samples":len(set(hashes))==1}
    ctx.close();return result

def main():
    paths=(("rc1",ROOT/"reference/rc1/World-Circuit.html"),("candidate",ROOT/"dist/dev10/World-Circuit.html"))
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",headless=True)
        try:result=[check(browser,path,tag) for tag,path in paths]
        finally:browser.close()
    output={"schema":"wc-mobile-canvas-stability-v1","browser":browser.version,"results":result,
        "same_state_hash_equal":result[0]["canvas_hashes"][0]==result[1]["canvas_hashes"][0]}
    out=Path(__file__).resolve().parent/"results"/"mobile-canvas-stability.json";out.parent.mkdir(parents=True,exist_ok=True);out.write_text(json.dumps(output,indent=2)+"\n");print(json.dumps(output,indent=2))
if __name__=="__main__":main()
