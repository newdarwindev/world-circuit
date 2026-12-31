#!/usr/bin/env python3
"""Repeatable offline rAF benchmark for World Circuit HTML builds.

Records the browser's actual rAF intervals and ordinary keyboard event path.
Dropped-frame counts are explicitly estimates; deadline misses are direct
interval comparisons against 16.667 ms, without tolerance or quantization fixes.
"""
import argparse
import hashlib
import json
import math
import os
import re
import statistics
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_APP = ROOT / "reference/rc1/World-Circuit.html"
TARGET_MS = 16.667


def percentile(values, p):
    """Linear-interpolated percentile, matching common inclusive definition."""
    if not values:
        return None
    ordered = sorted(values)
    pos = (len(ordered) - 1) * p / 100.0
    lo = math.floor(pos)
    hi = math.ceil(pos)
    return ordered[lo] + (ordered[hi] - ordered[lo]) * (pos - lo)


def summarize(samples):
    ds = [x["delta_ms"] for x in samples if x.get("delta_ms") is not None]
    return {
        "raf_callbacks": len(samples),
        "intervals": len(ds),
        "target_ms": TARGET_MS,
        "p50_ms": percentile(ds, 50),
        "p95_ms": percentile(ds, 95),
        "p99_ms": percentile(ds, 99),
        "max_ms": max(ds) if ds else None,
        "mean_ms": statistics.fmean(ds) if ds else None,
        "deadline_misses_gt_16_667_ms": sum(x > TARGET_MS for x in ds),
        # A callback gap longer than 1.5 target periods is treated as evidence
        # of one or more missed presentation opportunities. This is an estimate.
        "estimated_dropped_frames": sum(max(0, math.floor(x / TARGET_MS + 0.5) - 1) for x in ds),
    }


def self_test():
    assert percentile([], 95) is None
    assert percentile([1, 2, 3, 4], 50) == 2.5
    assert percentile([1, 2, 3, 4], 95) == 3.85
    assert summarize([])["deadline_misses_gt_16_667_ms"] == 0
    s = summarize([{"delta_ms": TARGET_MS}, {"delta_ms": 2 * TARGET_MS}, {"delta_ms": 50}])
    assert s["deadline_misses_gt_16_667_ms"] == 2
    assert s["estimated_dropped_frames"] == 3
    print("math self-test PASS")


INSTALL_OBSERVER = r"""() => {
  const start = performance.now();
  const samples = [];
  const keys = [];
  const phases = [];
  const changed = [];
  let last = null, phase = 'warmup', done = false;
  const longtasks = [], longframes = [];
  function observe(type, sink) {
    try { const o = new PerformanceObserver(list => sink.push(...list.getEntries().map(e => ({
      start_ms: e.startTime-start, duration_ms: e.duration, name: e.name || null,
      blocking_duration_ms: Number.isFinite(e.blockingDuration) ? e.blockingDuration : null,
      render_start_ms: Number.isFinite(e.renderStart) ? e.renderStart : null,
      style_and_layout_start_ms: Number.isFinite(e.styleAndLayoutStart) ? e.styleAndLayoutStart : null,
      scripts: e.scripts ? Array.from(e.scripts, s => ({start_ms:s.startTime-start, duration_ms:s.duration,
        invoker:s.invoker, invoker_type:s.invokerType, source_function:s.sourceFunctionName,
        source_url:s.sourceURL, forced_style_layout_ms:s.forcedStyleAndLayoutDuration})) : [],
      attribution: e.attribution ? Array.from(e.attribution, a => ({name:a.name, entry_type:a.entryType, container_type:a.containerType, container_name:a.containerName})) : []
    })))); o.observe({type, buffered:true}); return o; } catch (_) { return null; }
  }
  observe('longtask', longtasks);
  observe('long-animation-frame', longframes);
  window.__wcPerf = {
    markPhase(name) { phase = name; phases.push({name, at_ms:performance.now()-start,
      heap:performance.memory ? {used_js_heap_size:performance.memory.usedJSHeapSize,
        total_js_heap_size:performance.memory.totalJSHeapSize} : null}); },
    key(e) { keys.push({seq:keys.length+1,type:'keyboard',key:e.key, event_ms:e.timeStamp-start, received_ms:performance.now()-start, phase, state:null}); },
    pointer(e) { keys.push({seq:keys.length+1,type:'touch-or-pointer',key:null,event_ms:e.timeStamp-start,received_ms:performance.now()-start,phase,state:null}); },
    state(text) { const latest=keys[keys.length-1]; if(latest && latest.state===null) {
      latest.state=text; const row=latest; requestAnimationFrame(t=>changed.push({seq:row.seq,type:row.type,key:row.key,
        at_ms:t-start,event_to_changed_frame_ms:t-start-row.received_ms,state:text,phase:row.phase})); } },
    stop() { done = true; },
    result() { return {samples, keys, changed, phases, longtasks, longframes,
      heap: performance.memory ? {used_js_heap_size:performance.memory.usedJSHeapSize,
        total_js_heap_size:performance.memory.totalJSHeapSize, js_heap_size_limit:performance.memory.jsHeapSizeLimit} : null,
      capability:{longtask:!!window.PerformanceObserver && PerformanceObserver.supportedEntryTypes.includes('longtask'),
        long_animation_frame:!!window.PerformanceObserver && PerformanceObserver.supportedEntryTypes.includes('long-animation-frame'),
        memory:!!performance.memory}}; }
  };
  document.addEventListener('keydown', e => window.__wcPerf.key(e), true);
  document.addEventListener('pointerdown', e => window.__wcPerf.pointer(e), true);
  const nodes=Array.from(document.querySelectorAll('#game,#feedback,[role="application"]'));
  const readState=()=>nodes.map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ');
  window.__wcPerfState=readState();
  for(const node of nodes)new MutationObserver(()=>{const text=readState();
    if(text!==window.__wcPerfState){window.__wcPerfState=text;window.__wcPerf.state(text);}})
    .observe(node,{attributes:true,childList:true,characterData:true,subtree:true});
  function frame(t) { if (done) return; samples.push({at_ms:t-start, delta_ms:last===null?null:t-last, phase}); last=t; requestAnimationFrame(frame); }
  requestAnimationFrame(frame);
}"""


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def fitted_window(context, page, w, h):
    cdp = context.new_cdp_session(page)
    data = cdp.send("Browser.getWindowForTarget")
    cdp.send("Browser.setWindowBounds", {"windowId":data["windowId"], "bounds":{"width":max(w,data["bounds"]["width"]),"height":h+170}})
    page.wait_for_timeout(100)
    page.evaluate("() => new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)))")
    bounds = cdp.send("Browser.getWindowForTarget")["bounds"]
    cdp.detach()
    css=page.evaluate("[innerWidth,innerHeight]")
    if css != [w,h]: raise AssertionError({"expected_css_viewport":[w,h],"actual_css_viewport":css})
    return {"native":bounds,"css_viewport":css}


def run_trial(browser, app, output, width, height, profile, view, trace_index=1, quick=False):
    mobile=width<=640
    context = browser.new_context(offline=True, viewport={"width":width,"height":height}, device_scale_factor=2 if mobile else 1,
        has_touch=mobile,reduced_motion="reduce")
    page = context.new_page()
    page.set_default_timeout(5000)
    errors=[]; requests=[]
    page.on("pageerror", lambda e: errors.append(str(e)))
    page.on("request", lambda r: requests.append(r.url) if r.url.startswith(("http:","https:")) else None)
    window = fitted_window(context,page,width,height)
    launch_started=time.perf_counter()
    page.goto(app.as_uri(), wait_until="load")
    page.evaluate(INSTALL_OBSERVER)
    button = page.get_by_role("button",name=re.compile("^Play Portal Arcade$",re.I))
    button.wait_for(state="visible",timeout=5000)
    startup_to_hub_ms=(time.perf_counter()-launch_started)*1000
    button.click()
    page.locator('#player').wait_for(state="visible",timeout=5000)
    iframe=page.locator('#player').element_handle()
    if iframe is None: raise AssertionError("Player iframe did not open")
    target=iframe.content_frame()
    target.get_by_role("button",name=re.compile("Quiet Circuit",re.I)).click()
    target.get_by_role("button",name=re.compile("Practice",re.I)).first.click()
    target.wait_for_function("document.querySelector('#mode')?.textContent==='Practice'",timeout=5000)
    target.evaluate(INSTALL_OBSERVER)
    target.evaluate("window.__wcPerf.markPhase('warmup-active-practice')")
    target.evaluate("window.__wcPerfState=[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')")
    if not target.evaluate("!!window.__wcPerfState"):
        raise AssertionError("Active practice gameplay view not observed")
    def action_loop(seconds, phase_name, active):
        target.evaluate(f"window.__wcPerf.markPhase({json.dumps(phase_name)})")
        deadline=time.monotonic()+seconds
        i=0; verified=0; sent=0
        while time.monotonic()<deadline:
            mode=target.locator('#mode').inner_text().strip().casefold();game_state=target.evaluate("[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')")
            if mode!='practice' or not game_state:
                raise AssertionError({"phase":phase_name,"reason":"practice activity did not remain active",
                    "mode_text":mode,"game_state":game_state})
            if active:
                before=target.evaluate("[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')")
                key=["ArrowLeft","ArrowRight"][i%2];i+=1
                target.locator("body").press(key,timeout=1000)
                try:
                    target.wait_for_function("old => [...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ') !== old",arg=before,timeout=1000)
                except Exception as exc:
                    after=target.evaluate("[...document.querySelectorAll('#game,#feedback')].map(n=>n.getAttribute('aria-label')||n.textContent||'').join(' | ')")
                    raise AssertionError({"phase":phase_name,"input_index":i,"input":key,
                        "visible_state_before":before,"visible_state_after":after,"mode":target.locator('#mode').inner_text()}) from exc
                verified+=1;sent+=1
                page.wait_for_timeout(200)
            else:
                page.wait_for_timeout(100)
        return {"actions_sent":sent,"actions_with_visible_state_change":verified}
    if quick: warmup_s,idle_s,play_s=2,1,2
    elif profile=="standard": warmup_s,idle_s,play_s=60,30,60
    else: warmup_s,idle_s,play_s=60,120,480
    warmup=action_loop(warmup_s,"warmup",True)
    idle=action_loop(idle_s,"idle",False)
    measurement=action_loop(play_s,"playing",True)
    target.evaluate("window.__wcPerf.markPhase('finish')")
    target.evaluate("window.__wcPerf.stop()")
    page.wait_for_timeout(50)
    result=target.evaluate("window.__wcPerf.result()")
    for event in result["keys"]:
        next_frame=next((s for s in result["samples"] if s["at_ms"] >= event["received_ms"]),None)
        event["event_to_next_raf_ms"]=(next_frame["at_ms"]-event["received_ms"]) if next_frame else None
    summary=summarize(result["samples"])
    summary["by_phase"]={name:summarize([s for s in result["samples"] if s["phase"]==name]) for name in ("warmup","idle","playing")}
    key_latency=[e["event_to_next_raf_ms"] for e in result["keys"] if e["type"]=="keyboard" and e["event_to_next_raf_ms"] is not None]
    pointer_latency=[e["event_to_next_raf_ms"] for e in result["keys"] if e["type"]!="keyboard" and e["event_to_next_raf_ms"] is not None]
    summary["keyboard_events"] = sum(1 for e in result["keys"] if e["type"]=="keyboard")
    summary["pointer_events"] = sum(1 for e in result["keys"] if e["type"]!="keyboard")
    summary["keyboard_event_to_next_raf_p50_ms"] = percentile(key_latency,50)
    summary["keyboard_event_to_next_raf_p95_ms"] = percentile(key_latency,95)
    summary["keyboard_event_to_next_raf_p99_ms"] = percentile(key_latency,99)
    summary["touch_event_to_next_raf_p50_ms"] = percentile(pointer_latency,50)
    summary["touch_event_to_next_raf_p95_ms"] = percentile(pointer_latency,95)
    summary["touch_event_to_next_raf_p99_ms"] = percentile(pointer_latency,99)
    changed_latency=[e["event_to_changed_frame_ms"] for e in result["changed"]]
    keyboard_changed=[e["event_to_changed_frame_ms"] for e in result["changed"] if e["type"]=="keyboard"]
    pointer_changed=[e["event_to_changed_frame_ms"] for e in result["changed"] if e["type"]!="keyboard"]
    for prefix,values in (("input_event",changed_latency),("keyboard_event",keyboard_changed),("touch_event",pointer_changed)):
        summary[prefix+"_to_changed_frame_p50_ms"]=percentile(values,50)
        summary[prefix+"_to_changed_frame_p95_ms"]=percentile(values,95)
        summary[prefix+"_to_changed_frame_p99_ms"]=percentile(values,99)
    summary["actions_with_visible_state_change"] = sum(1 for e in result["changed"] if e["state"])
    entries = result["longtasks"] + result["longframes"]
    # Temporal overlap is recorded as association only; it does not establish cause.
    for entry in entries:
        a,b=entry["start_ms"],entry["start_ms"]+entry["duration_ms"]
        entry["overlapping_phases"]=[p["name"] for i,p in enumerate(result["phases"]) if p["at_ms"] <= b and (i+1 == len(result["phases"]) or result["phases"][i+1]["at_ms"] >= a)]
        entry["causality"]="not inferred; phase overlap is temporal association only"
    record={"schema":"wc-near-60hz-v2","started_utc":now(),"app":str(app),"app_sha256":hashlib.sha256(app.read_bytes()).hexdigest(),
      "benchmark_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
      "browser":browser.version,"offline":True,"viewport":{"width":width,"height":height,"dpr":2 if mobile else 1},"native_window":window,
      "startup_to_hub_ms":startup_to_hub_ms,
      "profile":profile,"view_label":view,"trace_index":trace_index,"viewport_class":"touch-sized-mobile" if mobile else "desktop","summary":summary,**result,
      "activity":{"game":"Portal Arcade / Quiet Circuit practice tile-selection loop","observed_mode":"Practice",
        "warmup":{"seconds":warmup_s,**warmup},"idle":{"seconds":idle_s,**idle},"measurement":{"seconds":play_s,**measurement},
        "verification":"active gameplay was entered by visible controls; each scripted tile-selection action had to change the visible cursor state in the game aria-label"},
      "notes":{"keyboard_latency":"event timestamp to next observed rAF can be derived from raw key and frame timestamps; event delivery is synthetic browser input, not physical-device latency",
      "dropped_frames":"estimate from rAF callback gaps; no compositor presentation feedback available",
      "deadline":"strict comparison delta_ms > 16.667 ms; no tolerance or quantization correction",
      "phase_attribution":"overlap only; no causal inference"},"page_errors":errors,"network_requests":requests}
    output.mkdir(parents=True,exist_ok=True)
    suffix=f"-trace{trace_index}" if profile=="full" else ""
    stem=f"{app.stem}-{profile}-{view}-{width}x{height}{suffix}"
    raw_path=output/(stem+".jsonl")
    with raw_path.open("w") as f:
        for row in result["samples"]: f.write(json.dumps({"kind":"raf",**row},separators=(",",":"))+"\n")
        for row in result["keys"]: f.write(json.dumps({"kind":"keydown",**row},separators=(",",":"))+"\n")
        for row in entries: f.write(json.dumps({"kind":"long-entry",**row},separators=(",",":"))+"\n")
    record["evidence"]={"raw_sha256":hashlib.sha256(raw_path.read_bytes()).hexdigest(),"app_sha256":record["app_sha256"],"benchmark_sha256":record["benchmark_sha256"]}
    (output/(stem+".json")).write_text(json.dumps(record,indent=2)+"\n")
    context.close()
    return record


def startup_check(browser,app,output,width,height,trace_index):
    mobile=width<=640
    context=browser.new_context(offline=True,viewport={"width":width,"height":height},device_scale_factor=2 if mobile else 1,
        has_touch=mobile,reduced_motion="reduce")
    page=context.new_page();errors=[]
    page.on("pageerror",lambda e:errors.append(str(e)))
    fit=fitted_window(context,page,width,height)
    start=time.perf_counter();page.goto(app.as_uri(),wait_until="load")
    page.get_by_role("button",name=re.compile("^Play Portal Arcade$",re.I)).wait_for(state="visible",timeout=5000)
    startup_ms=(time.perf_counter()-start)*1000
    digest=hashlib.sha256(app.read_bytes()).hexdigest()
    record={"schema":"wc-near-60hz-v2","profile":"full","trace_index":trace_index,
        "started_utc":now(),"app":str(app),"app_sha256":digest,
        "benchmark_sha256":hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),"browser":browser.version,
        "offline":True,"view_label":"2d","viewport_class":"touch-sized-mobile" if mobile else "desktop",
        "viewport":{"width":width,"height":height,"dpr":2 if mobile else 1},"native_window":fit,
        "startup_to_hub_ms":startup_ms,"summary":{"startup_to_hub_ms":startup_ms},"page_errors":errors,
        "notes":{"startup":"Fresh offline browser context through visible hub launch affordance; no game input."}}
    output.mkdir(parents=True,exist_ok=True)
    stem=f"{app.stem}-full-2d-{width}x{height}-trace{trace_index}"
    path=output/(stem+".json");path.write_text(json.dumps(record,indent=2)+"\n")
    context.close();return record


def comparison(paths):
    cases=[]
    for label,folder in zip(("a","b"),paths):
        for p in sorted(folder.glob("*.json")):
            try: d=json.loads(p.read_text())
            except (ValueError,OSError): continue
            if d.get("schema")!="wc-near-60hz-v2": continue
            vp=d["viewport"]
            key=(d["profile"],vp["width"],vp["height"],d.get("trace_index",1))
            cases.append((label,key,p,d))
    by={label:{} for label in ("a","b")}
    for label,key,p,d in cases: by[label][key]=(p,d)
    rows=[]
    for key in sorted(set(by["a"])|set(by["b"])):
        item={"case":{"profile":key[0],"viewport":[key[1],key[2]],"trace_index":key[3]}}
        for label in ("a","b"):
            if key not in by[label]: item[label]=None;continue
            p,d=by[label][key]; frames=d.get("longframes",[])
            causes=[]
            for lf in frames:
                if lf.get("scripts"):
                    causes.extend(x.get("invoker") or x.get("source_function") or x.get("source_url") or "script (unidentified)" for x in lf["scripts"])
                if lf.get("attribution"):
                    causes.extend(x.get("name") or x.get("container_name") or x.get("entry_type") or "attribution (unidentified)" for x in lf["attribution"])
            has_cause=lambda x:bool(x.get("scripts") or x.get("attribution"))
            item[label]={"app_sha256":d.get("app_sha256"),"runner_sha256":d.get("benchmark_sha256"),
                "raw_sha256":d.get("evidence",{}).get("raw_sha256"),"summary":d.get("summary"),
                "long_frames":{"count":len(frames),"associated_count":sum(has_cause(x) for x in frames),
                    "unknown_count":sum(not has_cause(x) for x in frames),"associated_cause_hints":sorted(set(causes))[:12]},
                "long_tasks":{"count":len(d.get("longtasks",[])),"associated_count":sum(has_cause(x) for x in d.get("longtasks",[])),
                    "unknown_count":sum(not has_cause(x) for x in d.get("longtasks",[]))},"source_file":p.name}
        if item["a"] and item["b"]:
            sa,sb=item["a"]["summary"],item["b"]["summary"]
            item["delta_b_minus_a"]={metric:(sb.get(metric)-sa.get(metric) if isinstance(sa.get(metric),(int,float)) and isinstance(sb.get(metric),(int,float)) else None)
                for metric in ("startup_to_hub_ms","p50_ms","p95_ms","p99_ms","deadline_misses_gt_16_667_ms","estimated_dropped_frames")}
        rows.append(item)
    return {"schema":"wc-near-60hz-comparison-v1","generated_utc":now(),"result_directories":[str(x) for x in paths],"cases":rows}


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--app",type=Path,default=DEFAULT_APP)
    ap.add_argument("--out",type=Path,default=ROOT/"tests/performance/results")
    profile=ap.add_mutually_exclusive_group()
    profile.add_argument("--standard",action="store_true",help="one 2m30s practice trace at desktop and mobile CSS sizes (about 5 minutes total)")
    profile.add_argument("--full",action="store_true",help="three sustained traces per size; each has 1m warm-up, 2m idle and 8m active practice")
    profile.add_argument("--quick",action="store_true",help="2s warm-up, 1s idle and 2s play per size; smoke only")
    ap.add_argument("--compare",nargs=2,type=Path,metavar=("A_DIR","B_DIR"),help="write concise A/B comparison JSON to --out")
    ap.add_argument("--self-test",action="store_true")
    args=ap.parse_args()
    if args.self_test: self_test(); return
    if args.compare:
        report=comparison([x.resolve() for x in args.compare])
        args.out.parent.mkdir(parents=True,exist_ok=True)
        args.out.write_text(json.dumps(report,indent=2)+"\n")
        print(json.dumps(report,indent=2));return
    app=args.app.resolve(); assert app.is_file(),app
    if args.out.suffix: raise SystemExit("--out must be a results directory (unless using --compare)")
    if args.quick: kind="quick";sizes=[(1280,720),(360,640)];trace_count=1
    elif args.full: kind="full";sizes=[(1280,720),(360,640)];trace_count=3
    else: kind="standard";sizes=[(1280,720),(360,640)];trace_count=1
    if args.app.resolve()==DEFAULT_APP.resolve():
        if hashlib.sha256(app.read_bytes()).hexdigest()!="bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec":
            raise SystemExit("RC1 path no longer matches the sealed baseline digest")
    executable=os.environ.get("CHROMIUM","/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=executable,headless=True)
        records=[]
        try:
            for size in sizes:
                for trace_index in range(1,trace_count+1):
                    r=run_trial(browser,app,args.out,*size,kind,"2d",trace_index=trace_index,quick=args.quick)
                    records.append(r)
                if kind=="full":
                    records.extend(startup_check(browser,app,args.out,*size,i) for i in (4,5))
        finally: browser.close()
    print(json.dumps([{"view":r["view_label"],"profile":r["profile"],"size":r["viewport"],"activity":r["activity"],**r["summary"]} for r in records],indent=2))

if __name__=="__main__": main()
