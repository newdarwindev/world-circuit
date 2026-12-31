#!/usr/bin/env python3
"""Encode the fictional Studio capture with ffmpeg, ffprobe and rsvg-convert.

    python3 native/qa/encode_meeting.py out/rehearsal/film-01/images

All cue ranges are half-open frame intervals. The original 1152×720 picture
and the 96 px text plate are two synchronized image sequences at 20 fps.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
from filecmp import cmp
from html import escape
import json
import os
from pathlib import Path
import subprocess
import tempfile


FPS, COUNT = 20, 480
WIDTH, HEIGHT, BAND = 1152, 720, 96
NAVY = "#0e1c2c"
COLORS = {"Lion": "#ffcd7e", "Eagle": "#7ee0d6", "Ganesha": "#ffac98"}
FONT = "Avenir Next, DejaVu Sans, sans-serif"
# The subtitles are written for this particular fictional story edit.
LINES = {
    "On air": ("Lion", "Eagle, are you still with us?"),
    "Eagle on the deck": ("Eagle", "Yes. Can you see me?"),
    "Lion passes the deck": ("Lion", "I can. When does Ferry 7 leave?"),
    "Eagle receives": ("Eagle", "Let me check."),
    "Ferry 7 departure": ("Eagle", "It leaves at 18:40."),
    "Ganesha takes the minutes": ("Ganesha", "First, listen."),
    "Drawing the handoff": ("Ganesha", "Then draw the handoff. Leave a clear next step."),
    "The finished note": ("Eagle", "I’ll tell the crew."),
    "Quiet moment": ("Pause", "Ganesha takes up the beads."),
    "Japa": ("Japa", "He counts in silence, one bead at a time."),
    "Closing bow": ("Close", "They bow together."),
}


@dataclass(frozen=True)
class Cue:
    start: int
    stop: int
    role: str
    text: str


def run(*args, data=None):
    return subprocess.run(args, input=data, stdout=subprocess.PIPE, check=True).stdout


def ffmpeg(*args):
    return run("ffmpeg", "-nostdin", "-v", "error", "-xerror", *args)


def read_cut(folder: Path) -> list[Cue]:
    cut = json.loads((folder / "cut.json").read_text(encoding="utf-8"))
    expected = {"schema": "wc-meeting-reel/1", "failure": "", "first": 0, "fps": FPS,
                "count": COUNT, "size": [WIDTH, HEIGHT], "audio": False, "pattern": "%05d.jpg"}
    if any(cut.get(key) != value for key, value in expected.items()):
        raise ValueError("Expected an error-free, silent 480-frame Meeting 04 cut")
    shots = cut["shots"]
    if [s["title"] for s in shots] != list(LINES):
        raise ValueError("Shot order does not match the Meeting 04 script")
    cues = []
    start = 0
    for shot in shots:
        if shot["first"] != start or not isinstance(shot["count"], int) or shot["count"] < 1:
            raise ValueError("Overlapping, missing or empty shot")
        stop = start + shot["count"]
        cues.append(Cue(start, stop, *LINES[shot["title"]]))
        start = stop
    names = sorted(p.name for p in folder.glob("*.jpg"))
    if start != COUNT or names != [f"{i:05d}.jpg" for i in range(COUNT)]:
        raise ValueError("Expected exactly 00000.jpg through 00479.jpg")
    for left, right in zip(names, names[1:]):
        if cmp(folder / left, folder / right, shallow=False):
            raise ValueError(f"Repeated input pictures {left} and {right}")
    dimensions = run("ffprobe", "-v", "error", "-framerate", str(FPS), "-start_number", "0",
                     "-show_entries", "frame=width,height", "-of", "csv=p=0", folder / "%05d.jpg")
    if dimensions.splitlines() != [f"{WIDTH},{HEIGHT}".encode()] * COUNT:
        raise ValueError("Wrong source dimensions or undecodable JPEG")
    return cues


def svg(path: Path, height: int, body: str) -> None:
    doc = f"""<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{height}"
        font-family="{FONT}" fill="#faf6ec">
        <rect width="100%" height="100%" fill="{NAVY}"/>{body}</svg>"""
    run("rsvg-convert", "--output", path, data=doc.encode())


def band(path: Path, cue: Cue) -> None:
    color = COLORS.get(cue.role, "#b1c7d7")
    style = "normal" if cue.role in COLORS else "italic"
    svg(path, BAND, f"""
        <text x="40" y="56" font-size="21" letter-spacing="2" font-weight="700"
              fill="{color}">{escape(cue.role.upper())}</text>
        <path d="M194 29V67" stroke="#425264" stroke-width="2"/>
        <text x="224" y="60" font-size="34" font-weight="500"
              font-style="{style}">{escape(cue.text)}</text>""")


def check_margins(plates: Path, count: int) -> None:
    # A font substitution may change the ink bounds. Inspect each rasterized
    # plate before encoding, including the gap either side of the separator.
    pixels = ffmpeg("-start_number", "0", "-i", plates / "cue-%d.png",
                    "-pix_fmt", "gray", "-f", "rawvideo", "-")
    stride = WIDTH * BAND
    if len(pixels) != count * stride:
        raise ValueError("Could not rasterize every caption")
    for i in range(count):
        plate = pixels[i * stride:(i + 1) * stride]
        rows = [plate[y:y + WIDTH] for y in range(0, stride, WIDTH)]
        border = plate[:12 * WIDTH] + plate[-12 * WIDTH:]
        gaps = b"".join(row[:20] + row[182:190] + row[199:207] + row[-24:] for row in rows)
        if max(border + gaps) > 65:
            raise ValueError(f"Caption {i + 1} touches its safe margin")
        if not all(any(max(row[a:b]) > 140 for row in rows) for a, b in ((20, 182), (207, WIDTH))):
            raise ValueError(f"Missing text in caption {i + 1}")


def timestamp(frame: int) -> str:
    ms = frame * 1000 // FPS
    return f"00:00:{ms // 1000:02d}.{ms % 1000:03d}"


def captions(cues: list[Cue]) -> str:
    rows = ["WEBVTT", ""]
    for cue in cues:
        line = f"<v {cue.role}>{cue.text}</v>" if cue.role in COLORS else f"[{cue.text}]"
        rows.extend([f"{timestamp(cue.start)} --> {timestamp(cue.stop)}", line, ""])
    return "\n".join(rows)


def encode(folder: Path, movie: Path, cues: list[Cue]) -> None:
    plates = movie.parent / "plates"
    plates.mkdir()
    for i, cue in enumerate(cues):
        master = plates / f"cue-{i}.png"
        band(master, cue)
        for n in range(cue.start, cue.stop):
            os.link(master, plates / f"{n:05d}.png")
    check_margins(plates, len(cues))
    # Both inputs carry exactly one sample per frame. No time rounding, concat
    # holds, or fps resampling at the edit boundaries. Only the plate is converted.
    image_input = ("-framerate", str(FPS), "-start_number", "0", "-i")
    ffmpeg(*image_input, folder / "%05d.jpg", *image_input, plates / "%05d.png",
           "-filter_complex", "[1:v]scale=out_range=full:out_color_matrix=bt601,format=yuvj420p[b];"
           "[0:v][b]vstack=inputs=2:shortest=1[out]", "-map", "[out]", "-an", "-map_metadata", "-1",
           "-fps_mode", "passthrough", "-c:v", "libx264", "-preset", "medium", "-crf", "14",
           "-pix_fmt", "yuvj420p", "-color_range", "pc", "-colorspace", "bt470bg",
           "-movflags", "+faststart", "-metadata", "title=Meeting 04 — The handoff", movie)


def verify(movie: Path) -> None:
    info = json.loads(run("ffprobe", "-v", "error", "-show_streams", "-of", "json", movie))
    stream, = info["streams"]
    if (stream["codec_name"] != "h264" or stream["avg_frame_rate"] != f"{FPS}/1"
            or int(stream["nb_frames"]) != COUNT or float(stream["duration"]) != COUNT / FPS
            or [stream["width"], stream["height"]] != [WIDTH, HEIGHT + BAND]):
        raise ValueError("Expected 24 seconds of silent H.264 video at 20 fps")
    data = ffmpeg("-i", movie, "-vf", f"crop={WIDTH}:{HEIGHT}:0:0", "-fps_mode", "passthrough",
                  "-f", "framemd5", "-")
    frames = [line.split(b",") for line in data.splitlines() if not line.startswith(b"#")]
    if [int(row[2]) for row in frames] != list(range(COUNT)):
        raise ValueError("Missing or repeated video timestamps")
    for i in range(1, COUNT):
        if frames[i][-1] == frames[i - 1][-1]:
            raise ValueError(f"Duplicated game picture at frame {i}")


def proof(movie: Path, sheet: Path, cues: list[Cue]) -> None:
    tiles = movie.parent / "tiles"
    tiles.mkdir()
    svg(tiles / "00.png", HEIGHT + BAND, """
        <text x="78" y="153" font-size="36" font-weight="700" letter-spacing="7"
              fill="#7ee0d6">MEETING 04</text>
        <text x="72" y="393" font-family="Georgia, serif" font-size="116">The handoff</text>
        <text x="79" y="493" font-size="44" fill="#c7d7e2">Director’s Cut  /  Silent rehearsal</text>
        <path d="M80 645H1072" stroke="#425264" stroke-width="2"/>
        <text x="78" y="722" font-size="36" fill="#ffcd7e">11 shots   ·   24 seconds   ·   20 fps</text>""")
    select = "+".join(f"eq(n,{(c.start + c.stop) // 2})" for c in cues)
    ffmpeg("-i", movie, "-vf", f"select='{select}'", "-fps_mode", "passthrough",
           "-start_number", "1", tiles / "%02d.png")
    if len(list(tiles.glob("*.png"))) != len(cues) + 1:
        raise ValueError("Missing a shot in the proof sheet")
    ffmpeg("-start_number", "0", "-i", tiles / "%02d.png",
           "-vf", "scale=576:408:flags=lanczos,tile=3x4:margin=16:padding=12:color=0x07111c",
           "-frames:v", "1", "-q:v", "2", "-update", "1", sheet)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("images", type=Path, help="Meeting reel directory containing cut.json and JPEGs")
    parser.add_argument("--output", type=Path, help="Destination MP4, defaults to Meeting-04.mp4 beside images/")
    args = parser.parse_args()
    folder = args.images.resolve()
    output = (args.output or folder.parent / "Meeting-04.mp4").resolve()
    if output.suffix.lower() != ".mp4":
        parser.error("--output must be an MP4 path")
    cues = read_cut(folder)
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        movie = Path(temp) / output.name
        sheet = movie.with_name(movie.stem + "-proof.jpg")
        vtt = movie.with_suffix(".vtt")
        encode(folder, movie, cues)
        verify(movie)
        proof(movie, sheet, cues)
        vtt.write_text(captions(cues), encoding="utf-8")
        for path in (movie, sheet, vtt):
            print(path.replace(output.parent / path.name))


if __name__ == "__main__":
    try:
        main()
    except (KeyError, OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"Meeting 04 encode failed — {error}") from error
