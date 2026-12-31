"""Validate the studio edit and encode or inspect its silent local screening copy."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import subprocess

MODES = {"portal-arcade", "zoo-shift", "world-anarchy", "game-mutation",
         "camera-tag", "windowball", "perspective-break", "director-cut"}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def check_cut(path):
    data = json.loads(path.read_text())
    shots = data["shots"]
    require(data["schema"] == "wc-screening/1" and not data["proofcuts"] and not data["failures"],
            "Incomplete edit")
    require(data["fps"] == 24 and data["size"] == [1920, 1080], "Expected 1080p24")
    require(len({s["artist"] for s in shots}) == 15 and len(shots) == 26, "Missing performer or shot")
    require(MODES.issubset({s["source"] for s in shots}), "Missing mode")
    cursor = 0
    for index, shot in enumerate(shots):
        require(shot["edit"] == index and shot["first"] == cursor and shot["count"] > 0, "Cut discontinuity")
        if shot["source"] in MODES | {"map", "mix"}:
            require(shot["distinct_media_frames"] >= shot["count"] * .4, "Frozen highlight")
        cursor += shot["count"]
    require(cursor == data["count"] == 1630, "Unexpected frame count")
    return data


def verify(movie, cut):
    info = json.loads(subprocess.check_output(
        ["ffprobe", "-v", "error", "-count_frames", "-show_streams", "-of", "json", movie]))
    stream, = info["streams"]
    require(stream["codec_type"] == "video" and stream["codec_name"] == "h264" and
            stream["pix_fmt"] in {"yuv420p", "yuvj420p"} and [stream["width"], stream["height"]] == cut["size"]
            and stream["avg_frame_rate"] == "24/1" and int(stream["nb_read_frames"]) == cut["count"],
            "Wrong video stream")
    raw = subprocess.check_output(["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-threads", "4",
                                   "-i", movie, "-vf", "scale=120:68,format=gray", "-f", "rawvideo", "-"])
    stride = 120 * 68
    require(len(raw) == cut["count"] * stride, "Incomplete decode")
    previous, repeated, low = None, 0, 256.
    squared = [v*v for v in range(256)]
    for i in range(0, len(raw), stride):
        frame = raw[i:i+stride]
        repeated += int(frame == previous)
        previous = frame
        mean = sum(frame)/stride
        low = min(low, math.sqrt(max(0, sum(squared[v] for v in frame)/stride - mean*mean)))
    require(low > 2 and not repeated, "Blank or identical consecutive frames at the audit resolution")
    return dict(sha256=hashlib.sha256(movie.read_bytes()).hexdigest(), fps=cut["fps"], frames=cut["count"],
                resolution=cut["size"], audio_streams=0, actors=len({r["artist"] for r in cut["shots"]}),
                shots=len(cut["shots"]), duration_s=float(stream["duration"]),
                grayscale_audit="Decoded all frames as 120 x 68 luminance using ffmpeg -xerror",
                adjacent_identical=repeated, min_spatial_stddev=round(low, 4))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cut", type=Path)
    parser.add_argument("movie", type=Path)
    parser.add_argument("--encode", action="store_true")
    args = parser.parse_args()
    os.umask(0o077)
    edit = check_cut(args.cut)
    if args.encode:
        subprocess.run(["ffmpeg", "-n", "-nostdin", "-loglevel", "error", "-framerate", "24",
                        "-i", args.cut.parent/"%05d.jpg", "-an", "-vcodec", "libx264", "-threads", "4",
                        "-pix_fmt", "yuv420p", "-crf", "16", "-movflags", "+faststart", args.movie], check=True)
    print(json.dumps(verify(args.movie, edit), indent=2))
