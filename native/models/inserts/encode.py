#!/usr/bin/env python3
"""Build the verified eight-second silent Ogg Theora insert with the existing native writer."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import shlex
import subprocess
import tempfile
import struct


ROOT = Path(__file__).resolve().parents[3]


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def require(ok, message):
    if not ok:
        raise ValueError(message)


def verify(source: Path):
    contract = json.loads((source / "intercut.json").read_bytes())
    motion = contract.get("motion", {})
    require(contract["audio"] is False and contract["width"] == 1280 and
            contract["height"] == 720 and contract["frames"] == 192 and
            contract["fps"] == 24 and "preview_frames" not in contract, "Timing or sound mismatch")
    require(motion.get("contact_frames") == 192 and motion["max_grip_distance_m"] <= .045
            and motion["max_joint_deviation_m"] <= .001, "Hand or joint registration mismatch")
    require(sha(ROOT/"native/project/highlights/camera-tag.ogv") == contract["screen_sha256"],
            "Wrong in-game recording")
    require(len(contract["sources"]) == 2 and {p["actor"] for p in contract["sources"]} == {"lion","eagle"},
            "Missing cast")
    contract["container"] = "PNG sequence"
    for part in contract["sources"]:
        require(part["file"] in {"native/project/lod2/lion.glb", "native/project/lod2/eagle.glb"},
                "Unexpected cast file")
        require(sha(ROOT/part["file"]) == part["sha256"], "Cast mismatch")
    folder = source/"frames"
    seen = []
    for n in range(1, 193):
        data = (folder / f"frame_{n:04}.png").read_bytes()
        require(data[:8] == b"\x89PNG\r\n\x1a\n" and struct.unpack(">II", data[16:24]) == (1280,720),
                f"Bad frame {n}")
        seen.append(hashlib.sha256(data).hexdigest())
    require(len(set(seen)) == 192, "Repeated rendered frames")
    return contract, seen


def encode(src: Path, target: Path):
    contract, frames = verify(src)
    target.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target) as work:
        stage = Path(work)
        cc = stage/"silent-reel"
        libs = shlex.split(subprocess.check_output(
            ["pkg-config","--cflags","--libs","theoraenc","ogg"], text=True))
        subprocess.run(["cc","-O2",str(ROOT/"native/tools/silent_reel.c"), *libs, "-o",str(cc)], check=True)
        destination = stage/"relay.ogv"
        cmd = ["ffmpeg","-nostdin","-v","error","-xerror","-framerate","24","-start_number","1",
               "-i",str(src/"frames/frame_%04d.png"),"-frames:v","192","-an","-pix_fmt","yuv420p",
               "-threads","2","-f","rawvideo","-"]
        with destination.open("wb") as out, subprocess.Popen(cmd,stdout=subprocess.PIPE) as raw:
            try:
                subprocess.run([str(cc)],stdin=raw.stdout,stdout=out,check=True)
            finally:
                raw.stdout.close()
            require(raw.wait() == 0, "Source decoding failed")
        report = json.loads(subprocess.check_output(["ffprobe","-v","error","-count_frames",
            "-show_streams","-of","json",str(destination)]))
        streams = report["streams"]
        require(len(streams)==1 and streams[0]["codec_name"]=="theora"
                and int(streams[0]["nb_read_frames"])==192
                and abs(float(streams[0]["duration"])-8.0)<.001, "Encoded clip failed validation")
        contract.pop("gpu",None)
        manifest = {"schema":"wc-cinema/1","id":"relay","sha256":sha(destination),"silent":True,
                    "file":"relay.ogv","motion":contract,"source_frame_sha256":frames}
        data = stage/"relay.json"
        data.write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")
        destination.replace(target/destination.name)
        data.replace(target/data.name)
        print("192 individual frames / 8 s / no audio")
        print("SHA-256", manifest["sha256"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("render", type=Path)
    parser.add_argument("--target",type=Path,default=ROOT/"native/project/cinema")
    args = parser.parse_args()
    encode(args.render, args.target)
