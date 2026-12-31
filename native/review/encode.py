"""Encode finished RC8 actor takes into silent review media and validate all frames."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import subprocess


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def encode(src, dst):
    data=json.loads((src/"captures.json").read_text())
    require(not data["failure"] and not data["test_only"] and data["engine"].startswith("4.5.1"), "incomplete capture")
    require([data[k] for k in ("width","height","fps")]==[1920,1080,24], "output format")
    kind=data["kind"]
    require(data["artist_count"]==len(data["clips"])=={"portrait":12,"room":15}[kind], "actor count")
    result=[]
    dst.mkdir(exist_ok=True,parents=True)
    for clip in data["clips"]:
        actor=clip["artist"]
        require(actor.isascii() and actor.isalpha() and actor.islower(), "actor")
        frames=clip["frames"]
        require(clip["count"]==len(frames)==192 and clip["distinct_pose_count"]>=144, "range")
        require(len({f["sha256"] for f in frames})>=185, actor+" repeated frames")
        for i,f in enumerate(frames):
            require(f["i"]==i and sha(src/actor/("%03d.jpg"%i))==f["sha256"], actor+" frame continuity")
            camera="P" if kind=="portrait" else ("C" if 72<=i<120 else "A")
            require(f["camera"]==camera, actor+" cut")
        path=dst/(actor+".mp4")
        item=dst/(actor+".json")
        pin=hashlib.sha256(json.dumps(clip,sort_keys=True).encode()).hexdigest()
        if item.exists():
            record=json.loads(item.read_text())
            require(record["capture_sha256"]==pin and record["sha256"]==sha(path), actor+" prior run mismatch")
        else:
            temp=dst/(actor+".working.mp4")
            subprocess.run([
                "ffmpeg","-nostdin","-v","error","-xerror","-y","-threads","2","-framerate","24",
                "-i",str(src/actor/"%03d.jpg"),"-map_metadata","-1","-an","-vf",
                "scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p",
                "-colorspace","bt709","-color_trc","bt709","-color_primaries","bt709",
                "-c:v","libx264","-preset","veryfast","-threads","3","-crf","16","-g","24",
                "-movflags","+faststart",str(temp)],check=True)
            stream,=json.loads(subprocess.check_output([
                "ffprobe","-v","error","-show_streams","-of","json",str(temp)]))["streams"]
            require([stream[k] for k in ("codec_name","pix_fmt","width","height","avg_frame_rate")]==
                    ["h264","yuv420p",1920,1080,"24/1"] and float(stream["duration"])==8,actor+" video format")
            pixels=subprocess.check_output(["ffmpeg","-nostdin","-xerror","-v","error","-threads","3",
                    "-i",str(temp),"-vf","scale=128:72,format=gray","-f","rawvideo","-"])
            size=128*72
            require(len(pixels)==size*192,actor+" decode")
            rows=[pixels[i:i+size] for i in range(0,len(pixels),size)]
            require(all(max(x)-min(x)>72 for x in rows),actor+" low contrast frame")
            require(len(set(rows))>=185,actor+" frozen output")
            temp.replace(path)
            record={"artist":actor,"kind":kind,"frames":192,"audio":False,"size":[1920,1080],"fps":24,
                    "sha256":sha(path),"capture_sha256":pin,"bytes":path.stat().st_size,
                    "distinct_luminance_samples":len(set(rows)),"rig_sha256":clip["rig"],
                    "distinct_poses":clip["distinct_pose_count"]}
            item.write_text(json.dumps(record,indent=2)+"\n")
        result.append(record)
        print(record["artist"],record["bytes"],record["distinct_poses"],flush=True)
    (dst/"reports.json").write_text(json.dumps(result,indent=2)+"\n")


if __name__=="__main__":
    os.umask(0o077)
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("frames",type=Path)
    p.add_argument("output",type=Path)
    args=p.parse_args()
    encode(args.frames,args.output)
