#!/usr/bin/env python3
"""Compare an exact visible Quiet Circuit cursor-input schedule across builds."""
import argparse
import hashlib
import importlib.util
import json
import os
import statistics
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import sync_playwright

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
CHROME=os.environ.get("CHROMIUM","/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
BASELINE=ROOT/"reference/rc1/World-Circuit.html"
CANDIDATE=ROOT/"dist/dev10/World-Circuit.html"
ACTION_COUNT=90
PERIOD_MS=150
TARGET_MS=16.667

spec=importlib.util.spec_from_file_location("wc_benchmark_pinned",ROOT/"tests/performance/benchmark.py")
benchmark=importlib.util.module_from_spec(spec);spec.loader.exec_module(benchmark)


def now(): return datetime.now(timezone.utc).isoformat(timespec="seconds")


SAMPLER=r"""() => {
 const start=performance.now(), samples=[], events=[];let last=null,pending=null,stopped=false;
 function raf(t){if(stopped)return;samples.push({at_ms:t-start,delta_ms:last===null?null:t-last});last=t;requestAnimationFrame(raf)}
 document.addEventListener('keydown',e=>{if(e.key!=='ArrowRight')return;const row={seq:events.length+1,key:e.key,event_ms:e.timeStamp-start,received_ms:performance.now()-start,changed_frame_ms:null};events.push(row);pending=row},true);
 const node=document.querySelector('#game');
 if(!node)throw new Error('Visible game canvas #game was not found');
 new MutationObserver(()=>{if(!pending)return;const row=pending;pending=null;requestAnimationFrame(t=>row.changed_frame_ms=t-start)})
   .observe(node,{attributes:true,characterData:true,childList:true,subtree:true});
 window.__fixedPerf={samples,events,stop(){stopped=true},result(){return {samples,events}}};requestAnimationFrame(raf);
}"""


def game_state(frame):
    return frame.evaluate("[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')")


def run_one(browser,app,tag,width,height,out):
    mobile=width<=640
    context=browser.new_context(offline=True,viewport={"width":width,"height":height},device_scale_factor=2 if mobile else 1,
        has_touch=mobile,reduced_motion="reduce")
    page=context.new_page();page.set_default_timeout(5000);errors=[];remote=[]
    page.on("pageerror",lambda e:errors.append(str(e)))
    page.on("request",lambda r:remote.append(r.url) if r.url.startswith(("http:","https:")) else None)
    fitted=benchmark.fitted_window(context,page,width,height)
    page.goto(app.as_uri(),wait_until="load")
    page.get_by_role("button",name="Play Portal Arcade").wait_for(state="visible",timeout=5000)
    page.get_by_role("button",name="Play Portal Arcade").click()
    page.locator("#player").wait_for(state="visible",timeout=5000)
    child=page.locator("#player").element_handle().content_frame()
    child.get_by_role("button",name="Quiet Circuit").click()
    child.get_by_role("button",name="Practice").first.click()
    child.wait_for_function("document.querySelector('#mode')?.textContent==='Practice'",timeout=5000)
    if child.locator("#mode").inner_text().strip().casefold()!="practice":raise AssertionError("practice mode not active")
    child.wait_for_timeout(3000)
    canvas=child.locator("#game")
    element=canvas.evaluate("n=>({tag:n.tagName,width:n.width||null,height:n.height||null,rect:(()=>{const r=n.getBoundingClientRect();return [r.width,r.height]})(),role:n.getAttribute('role')})")
    initial_state=game_state(child)
    initial_png=canvas.screenshot()
    initial_png_sha=hashlib.sha256(initial_png).hexdigest()
    child.evaluate(SAMPLER)
    samples=[]; states=[]; bitmap_hashes=[initial_png_sha];changed_bitmaps=0;late_schedule_slots=0
    start=time.monotonic();prior_png=initial_png
    for index in range(ACTION_COUNT):
        target=start+index*PERIOD_MS/1000
        wait=target-time.monotonic()
        if wait>0:time.sleep(wait)
        else:late_schedule_slots+=1
        before=game_state(child)
        child.locator("body").press("ArrowRight",timeout=3000)
        child.wait_for_function("old=>[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')!==old",arg=before,timeout=1000)
        state=game_state(child);states.append(state)
        pixels=canvas.screenshot();digest=hashlib.sha256(pixels).hexdigest();bitmap_hashes.append(digest)
        if pixels!=prior_png:changed_bitmaps+=1
        prior_png=pixels
    elapsed_ms=(time.monotonic()-start)*1000
    child.evaluate("window.__fixedPerf.stop()")
    page.wait_for_timeout(50)
    sampled=child.evaluate("window.__fixedPerf.result()")
    frames=sampled["samples"];events=sampled["events"]
    # Align event frame attribution and screenshot evidence by fixed sequence number.
    elapsed=[e["changed_frame_ms"]-e["received_ms"] for e in events if e["changed_frame_ms"] is not None]
    intervals=[f["delta_ms"] for f in frames if f["delta_ms"] is not None]
    frame_summary=benchmark.summarize(frames)
    record={"schema":"wc-fixed-actions-v1","tag":tag,"app":str(app),"app_sha256":hashlib.sha256(app.read_bytes()).hexdigest(),
      "runner_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),"benchmark_sha256":hashlib.sha256((ROOT/"tests/performance/benchmark.py").read_bytes()).hexdigest(),
      "started_utc":now(),"browser":browser.version,"offline":True,"view":"2d","viewport":{"width":width,"height":height,"dpr":2 if mobile else 1},
      "native_window":fitted,"activity":{"game":"Portal Arcade / Quiet Circuit Practice","mode":"Practice","initial_accessible_state":initial_state,
        "initial_canvas_png_sha256":initial_png_sha,"cursor_actions_requested":ACTION_COUNT,"cursor_actions_received":len(events),
        "cursor_actions_with_visible_state_change":len(states),"final_accessible_state":states[-1] if states else None,
        "state_sequence_sha256":hashlib.sha256("\n".join(states).encode()).hexdigest(),
        "canvas_pixel_change_count":changed_bitmaps,"canvas_pixel_samples":len(bitmap_hashes),"canvas_element":element},
      "schedule":{"source":"fixed monotonic Python target schedule with ordinary visible keyboard actions","period_ms_requested":PERIOD_MS,
        "operation_count_requested":ACTION_COUNT,"late_schedule_slots":late_schedule_slots,"operation_window_ms":elapsed_ms,
        "actual_input_intervals_ms":{"p50":benchmark.percentile([events[i]["event_ms"]-events[i-1]["event_ms"] for i in range(1,len(events))],50),
          "p95":benchmark.percentile([events[i]["event_ms"]-events[i-1]["event_ms"] for i in range(1,len(events))],95)},
        "render_scheduler":"requestAnimationFrame in the embedded game frame","draw_backend":"visible HTML canvas; canvas context backend not introspected"},
      "raf_callbacks":len(frames),"raf_intervals":frame_summary,"input_event_to_changed_frame_ms":{"p50":benchmark.percentile(elapsed,50),"p95":benchmark.percentile(elapsed,95),"p99":benchmark.percentile(elapsed,99)},
      "page_errors":errors,"network_requests":remote,"raw_sha256":None}
    out.mkdir(parents=True,exist_ok=True)
    stem=f"{tag}-{width}x{height}"
    raw=out/(stem+".jsonl")
    with raw.open("w") as f:
        for r in frames:f.write(json.dumps({"kind":"raf",**r},separators=(",",":"))+"\n")
        for r in events:f.write(json.dumps({"kind":"input",**r},separators=(",",":"))+"\n")
        for i,h in enumerate(bitmap_hashes):f.write(json.dumps({"kind":"canvas-pixels","seq":i,"sha256":h},separators=(",",":"))+"\n")
    record["raw_sha256"]=hashlib.sha256(raw.read_bytes()).hexdigest()
    (out/(stem+".json")).write_text(json.dumps(record,indent=2)+"\n")
    context.close();return record


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--rc1",type=Path,default=BASELINE)
    ap.add_argument("--candidate",type=Path,default=CANDIDATE)
    ap.add_argument("--out",type=Path,default=HERE/"results")
    args=ap.parse_args()
    rc1=args.rc1.resolve();candidate=args.candidate.resolve()
    if not rc1.is_file() or not candidate.is_file():raise SystemExit("both --rc1 and --candidate local HTML files are required")
    if hashlib.sha256(rc1.read_bytes()).hexdigest()!="bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec":raise SystemExit("reference RC1 digest mismatch")
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=CHROME,headless=True)
        records=[]
        try:
            for w,h in ((1280,720),(360,640)):
                records.append(run_one(browser,rc1,"rc1",w,h,args.out))
                records.append(run_one(browser,candidate,"candidate",w,h,args.out))
        finally:browser.close()
    rows=[]
    for size in ((1280,720),(360,640)):
        a=next(x for x in records if x["tag"]=="rc1" and x["viewport"]["width"]==size[0])
        b=next(x for x in records if x["tag"]=="candidate" and x["viewport"]["width"]==size[0])
        rows.append({"viewport":[*size],"identical_initial_canvas":a["activity"]["initial_canvas_png_sha256"]==b["activity"]["initial_canvas_png_sha256"],
          "identical_initial_accessible_state":a["activity"]["initial_accessible_state"]==b["activity"]["initial_accessible_state"],
          "operation_counts_equal":a["activity"]["cursor_actions_received"]==b["activity"]["cursor_actions_received"]==ACTION_COUNT,
          "visible_state_sequences_equal":a["activity"]["state_sequence_sha256"]==b["activity"]["state_sequence_sha256"],
          "rc1":{"app_sha256":a["app_sha256"],"raw_sha256":a["raw_sha256"],"raf_callbacks":a["raf_callbacks"],"p50_ms":a["raf_intervals"]["p50_ms"],"p95_ms":a["raf_intervals"]["p95_ms"],"p99_ms":a["raf_intervals"]["p99_ms"],"deadline_misses":a["raf_intervals"]["deadline_misses_gt_16_667_ms"],"estimated_drops":a["raf_intervals"]["estimated_dropped_frames"],"canvas_pixel_changes":a["activity"]["canvas_pixel_change_count"]},
          "candidate":{"app_sha256":b["app_sha256"],"raw_sha256":b["raw_sha256"],"raf_callbacks":b["raf_callbacks"],"p50_ms":b["raf_intervals"]["p50_ms"],"p95_ms":b["raf_intervals"]["p95_ms"],"p99_ms":b["raf_intervals"]["p99_ms"],"deadline_misses":b["raf_intervals"]["deadline_misses_gt_16_667_ms"],"estimated_drops":b["raf_intervals"]["estimated_dropped_frames"],"canvas_pixel_changes":b["activity"]["canvas_pixel_change_count"]}})
    report={"schema":"wc-fixed-actions-comparison-v1","generated_utc":now(),"action_count":ACTION_COUNT,"period_ms_requested":PERIOD_MS,
      "rc1_sha256":hashlib.sha256(rc1.read_bytes()).hexdigest(),"candidate_sha256":hashlib.sha256(candidate.read_bytes()).hexdigest(),"cases":rows}
    (args.out/"comparison.json").write_text(json.dumps(report,indent=2)+"\n")
    print(json.dumps(report,indent=2))

if __name__=="__main__":main()
