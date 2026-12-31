from pathlib import Path
import csv,json,sys,os,subprocess,hashlib
os.umask(0o077)
work=Path("private/dec31/rc8/performances").resolve()
def read(p):return json.loads(p.read_bytes())
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
out=Path("native/handoff/Evidence/Screening")
schedule=[]
lines=[]
frames=[]
stats=[]
for kind in ("room","portrait"):
    shots=read(work/(kind+"-final")/"captures.json")
    reports=read(work/kind/"reports.json")
    assert len(shots["clips"])==len(reports)==(15 if kind=="room" else 12)
    for clip,rec in zip(shots["clips"],reports):
        who=clip['artist']
        assert who==rec["artist"] and rec["sha256"]==sha(work/kind/(who+".mp4"))
        assert clip["distinct_pose_count"]==rec["distinct_luminance_samples"]==clip["count"]==192
        seen=flagged=outside=probes=0
        if kind=='room':
            for take in clip['frames']:
                m=take['monitor']
                include=take['camera']=="A" or m["seen"]>=32
                if include:
                    seen+=1
                    if not m["signal"]:flagged+=1
                else:outside+=1
                if "camera" in m:
                    assert m["camera"]["signal"]
                    probes+=1
                lines.append([who,take["i"],take["camera"],m["seen"],round(m["mean"],6),round(m["range"],6),int(m["dark"]),int(m["signal"]) if include else "OUT_OF_FRAME",int(m["camera"]["signal"]) if "camera" in m else ""])
            assert seen+outside==192 and flagged==0 and probes>=6
        stats.append([kind,who,192,seen,outside,flagged,probes,rec["sha256"]])
for name,items,header in [("Signal",lines,"artist frame camera sampled mean range dark visible_signal source_probe"),("Performances",stats,"kind artist frames panel_in_view outside_shot missing source_probes sha256")]:
    with (out/(name+".csv")).open("w") as stream:
        writer=csv.writer(stream,lineterminator="\n");writer.writerow(header.split());writer.writerows(items)
for item in read(work/"room"/"reports.json"):
    who=item['artist']
    for kind in ("room","portrait"):
        p=work/(kind+"-final")/who
        if not p.is_dir():continue
        first=137-6 if kind=="portrait" else 9
        if kind=="portrait":first=47
        if kind=="room" and who in ("otter","leopard","beetle"):first=52
        n=60
        schedule.append(dict(actor=who,view=kind,source_start_frame=first,frames=n,edit_start=len(frames)))
        for i in range(first,first+n):
            file=p/("%03d.jpg"%i)
            assert file.is_file()
            frames.append(file)
assert len(frames)==1620
print("STUDIO",len(lines),sum(q[3] for q in stats),sum(q[4] for q in stats),sum(q[5] for q in stats),len(frames),flush=True)
(out/"Edit.json").write_text(json.dumps(schedule,indent=2)+"\n")
if "film" in sys.argv:
    destination=Path("releases/World-Circuit-Studio-RC8.mp4")
    assert not destination.exists()
    p=subprocess.Popen(["ffmpeg","-nostdin","-hide_banner","-loglevel","error","-r","24","-f","image2pipe","-vcodec","mjpeg","-i","-","-c:v","libx264","-preset","fast","-threads","5","-crf","15","-pix_fmt","yuv420p","-vf","scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709","-an","-movflags","+faststart","-colorspace","bt709","-color_primaries","bt709","-color_trc","bt709",str(destination)],stdin=subprocess.PIPE)
    for f in frames:p.stdin.write(f.read_bytes())
    p.stdin.close()
    assert p.wait()==0
    m=json.loads(subprocess.check_output(["ffprobe","-v","error","-show_streams","-of","json",str(destination)]))["streams"]
    assert len(m)==1 and int(m[0]["nb_frames"])==1620 and m[0]["r_frame_rate"]=="24/1" and (m[0]["width"],m[0]["height"])==(1920,1080)
    subprocess.run(["ffmpeg","-nostdin","-v","error","-xerror","-i",str(destination),"-f","null","-"],check=True)
    print("CUT",destination.stat().st_size,sha(destination))
