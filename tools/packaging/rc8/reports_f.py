from handoff import *
def stats():
    results=[]
    summary=[]
    for label in ("Default","RC7-default"):
        for station in ("Lion","Strix"):
            folder=V/"Timing"/label/station
            analysis=json.loads((folder/"analysis.json").read_text())
            meta=json.loads((folder/"manifest.json").read_text())
            assert not analysis["errors"] and not meta['errors'] and meta["actual_drawable"]==[1920,1080]
            assert len(analysis["cases"])==5
            for case in analysis["cases"]:
                assert not case["errors"]
                p50,p95,p99=["%.3f"%(case["frame_interval_us"][q+"_nearest_rank"]/1000) for q in ("p50","p95","p99")]
                n=case["sample_count"]
                a,b,miss=case['strict_over_16_667_ms_count'],case['strict_over_33_333_ms_count'],case['approx_missed_refresh_slots_total']
                calls,prims=[int(case[k]["p50_nearest_rank"]) for k in ("draw_calls","primitives")]
                mem=round(case["video_mem_bytes"]["p50_nearest_rank"]/1048576,1)
                gpu=case["main_viewport_gpu_ms"].get("p95_nearest_rank")
                assert bool(a)==(not case["strict_60fps_every_interval"])
                row=[label,station,case["name"],n,p50,p95,p99,a,b,miss,calls,prims,mem,round(gpu,3) if gpu else "UNKNOWN",case["gpu_timestamp_raw_count"],"FAIL" if a else "PASS"]
                results.append(row)
                if label=="Default":
                    summary.append("| "+" | ".join(map(str,row[1:10]))+" |")
    table(V/"Timing/frames.csv",["run","desktop","workload","samples","p50_ms","p95_ms","p99_ms","over_16_667ms","over_33_333ms","approx_missed_refresh_slots","draws_p50","primitives_p50","video_memory_mib_p50","main_viewport_gpu_ms_p95","gpu_time_marks","strict_outcome"],results)
    return "\n".join(summary)

def register():
    original=list(csv.DictReader(open("committed/Release/WORK-REGISTER.csv")))
    docs=[]
    for i,r in enumerate(original):
        if i<8:
            evidence="Offline game launch, live texture and exit. "+[
                "Portal Arcade won 1–0. One badge reopened.",
                "Zoo Shift featured on the guest call.",
                "Rule changes remain with the game.",
                "Mapped input changed play. Pause and pause release were observed.",
                "Internal ID world-anarchy retained.",
                "Tracked position moved through a natural 0–5 loss.",
                "Joint controls use the existing offline implementation.",
                "Choreography and Mimic retain their RC6 surface."][i]
            docs.append([r["id"],r["package"],"READY",r["boundary"],r["revision"],evidence,"Review human balance and controls on the intended hardware. No separate native rewrite."])
    entries=[
        ("READY","native/bridge | native/project/app/game_surface.gd","Pinned RC6 game. Local observations, save and bridge checks.","Browser and Studio saves are separate."),
        ("READY","src | research | native/project/highlights","Preserved deterministic runs. Film transport and safe preview return tested.","Replay authority stays in the simulation. No deterministic pixel claim."),
        ("READY","native/project/circuit | native/project/app/deck.gd","Eight miniatures, routes, focus, guest call, gallery and control checks.","Physical mobile and controller reach remain unknown."),
        ("READY","native/project/app | native/project/studio | native/project/portrait","Metal render suite and Vulkan subset. Live and projected sources.","Unseen drivers and larger simultaneous feeds need measurement."),
        ("READY","native/art | native/project/cast | native/project/sets","15 animated cast members, three detail levels, 12 outfits, 15 panoramas.","Identity, reverse silhouette and publication rights require separate approval."),
        ("READY","native/project/takes | native/director","Validated authored shots, local cue exchange, no user scripts. RC6 voting retained.","No free-form external source ingestion."),
        ("READY","research | Release/Circuit-Lab.html","Stage E held-out 24 routes and 192 stop tapes preserved.","Learned player won 26/64 stops. No policy won an eight-stop route."),
        ("UNKNOWN","tests/independent | native/project/qa | native/tests","35 Lion automated groups, nine on Strix plus a separate stream check.","Independent human review, physical devices and real co-op unavailable."),
        ("BLOCKED","native/project/qa/frame_times.gd | native/tests/frame_times","Five matched measured workloads per desktop. See Evidence/Timing.","16.667 ms strict frame budget missed on both desktops."),
        ("READY","native/tools | native/launch","One private candidate, SHA-256 inventory and clean offline rebuild gate.","Owner review only. Release approval is pending.")]
    for r,(state,boundary,evidence,gap) in zip(original[8:],entries):
        docs.append([r["id"],r["package"],state,boundary,r["revision"],evidence,gap])
    assert len(docs)==18
    table(R/"WORK-REGISTER.csv",["id","package","state","source_boundary","inherited_RC6_lane_hash","integrated_evidence","remaining"],docs)
    tests=[
        ["E preserved","Game-only simulator","PASS","192 matched stop tapes over 24 held-out routes. Scripted 54/64, learned 26/64, random 8/64. No eight-win route.","Source.zip / Release/NOTES.md"],
        ["E preserved","Offline browser circuit","PASS","8 wins and 8 replay matches. Single automation driver operated both seats.","Source.zip / Release/Evidence"],
        ["F","Studio integration","PASS","12 headless, 13 rendered, 10 interactive groups passed on Lion.","Evidence/Native-runs.csv"],
        ["F","Alternate renderer","PASS","Strix Vulkan passed 229 checks and 12 portrait renders in nine selected groups.","Evidence/Strix"],
        ["F","Strix game pipe","PASS","1200 × 720 frames. 15 counted in 973 ms including launch. No throughput claim.","Evidence/Strix/pipe.txt"],
        ["F","Portal Arcade persistence","PASS","1–0 qualifying win, one badge. A fresh child restored the badge once.","Evidence/Lion/Rounds/passport/passport.json"],
        ["F","Windowball","PASS","Natural 0–5 loss, coordinate tracking and texture release observed.","Evidence/Lion/Rounds/tracking/tracking.json"],
        ["F","Bridge recovery","PASS","Seven journal cases and ten live browser checks.","Evidence/Bridge"],
        ["F","Game image transport","MEASURED","6 s Camera Tag trials during rendering. 22 fps snapshot, 57 fps screencast.","Evidence/Bridge/perf.json"],
        ["F","Rig and material validation","PASS","Motion and skin reports, three mesh detail levels. Numerical checks only.","Evidence/Art"],
        ["F","Hand positions before correction","FAIL","Four anchors exceeded 3 mm. Replaced by the bounded regression below.","Evidence/Art/grip-before.json"],
        ["F","Hand positions after correction","PASS","768 samples over four actors. All within tolerance.","Evidence/Lion/Headless/grip/grip.json"],
        ["F","Matte and overlay checks","PASS","144 synthetic cases, 24 crop checks, six GPU patches and two revocations on Lion.","Evidence/Lion/Rendered/overlays/overlay-qa.json"],
        ["F","Blender MCP","PASS","Two clients, 13 tools, 59 compared calls, Blender proof at Owl frame 48.","Evidence/Blender"],
        ["F","Workshop","PASS","17 files rebuilt, reopened and rendered. Imported triangle counts equal each frozen GLB.","Evidence/Blender/workshop.json"],
        ["F","Programmed screening","PASS","27 takes with 192 distinct poses and 192 different sampled images each. 2,832 in-frame panel samples, zero missing. The other 48 frames were close-ups outside the panel.","Evidence/Screening/Signal.csv"],
        ["F","Offline guide","PASS","42 gallery combinations per size at 1366 × 920 and 390 × 844. All links resolved in the complete kit.","Evidence/Screening/guide.json"],
        ["F","Screening interface","PASS","27 views per size at 1440 and 390 pixels wide. Session A and B loaded 15 codes each. Synthetic check only.","Evidence/Screening/sessions.json"],
        ["F","Projected feed before correction","FAIL","Lion lost the camera source and the Tiger screen after a forced blackout.","Evidence/Recovery/Prior-failure.json"],
        ["F","Projected feed after correction","PASS","46 checks passed three times on Lion and in both integrated runs. A forced binding failure and a blocked source both recovered. Permanent failure stopped after two attempts.","Evidence/Recovery"],
        ["F","Interactive studio controls","PASS","30 checks at each of two viewport sizes on each renderer. Desk, recorded phone, live pause and primary selection.","Evidence/Lion/Rounds/switching/mix.json"],
        ["F","Animation cues","PASS","Synthetic loop, tracking, pause, loss and win responses on all 12 portraits.","Evidence/Art/gestures.json"],
        ["F","Inset geometry","PASS","30 full and reduced configurations. Up to 942 triangles and 6 mesh instances.","Evidence/Art/windows.json"],
        ["F","Room maps","PASS","15 masters at 4096 × 2048, calibration and six cube faces. Fixed origin.","Evidence/Art/panorama.json"],
        ["F","Timing integrity","PASS","Both hosts completed the 5 × 120 s protocol with 10 s warmup per case.","Evidence/Timing/Default"],
        ["F","60 FPS","FAIL","Both hosts exceeded 16.667 ms in each workload.","Evidence/Timing/frames.csv"],
        ["F","Identity and silhouette","UNKNOWN","No blind likeness sign-off, 3% claim or production art approval.","PLAYTEST.html"],
        ["F","Physical devices, two humans, controllers and scale","UNKNOWN","Desktop layout tests and synthetic inputs cannot establish these outcomes.","NOTES.md"]]
    table(R/"TESTS.csv",["stage","check","outcome","observation","record"],tests)

if __name__=="__main__":
    register()
    if "notes" in sys.argv:
        notes=(Q/"F-notes.md").read_text().replace("@timing@",stats()).replace("@project@",DIG).replace("@payload@",PAY)
        write(R/"NOTES.md",notes)
        write(D/"rc7-tree/docs/checkpoints/F.md",notes)
        write(Path("docs/checkpoints/F.md"),notes)
