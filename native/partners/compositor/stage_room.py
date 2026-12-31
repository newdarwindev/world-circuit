"""Bounded, offline game-frame compositor for the Director's Cut stage.

The upstream local meeting-camera-compositor package remains an input-only
dependency. This module imports its pinned filtergraph and fixture geometry;
it does not copy or modify that package.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import zlib
import threading


UPSTREAM = Path.home() / "work/meeting-camera-compositor"
PINNED = {
    "room.py": "91212500d54d61347710e0cf5b09fcfc8d7a570d1b1359d01baf500c8cc59bf8",
    "fixture.py": "874d716cf29c84618f818a30f551fa0b60f15f788a81e5b21dda3e0689f60633",
    "ffmpeg_version": "9.1",
}
MAX_INPUT_BYTES = 12 * 1024 * 1024
READ_TIMEOUT_SECONDS = 4.0


def _sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def _load_upstream():
    repo = UPSTREAM.expanduser().resolve(strict=True)
    hashes = {name: _sha256(repo / name) for name in PINNED if name.endswith(".py")}
    expected = {name: value for name, value in PINNED.items() if name.endswith(".py")}
    if hashes != expected:
        raise RuntimeError("Pinned meeting-camera-compositor source changed.")
    room_spec = importlib.util.spec_from_file_location("stage_room_pinned_room", repo / "room.py")
    if room_spec is None or room_spec.loader is None:
        raise RuntimeError("Could not load pinned upstream room.py.")
    room = importlib.util.module_from_spec(room_spec)
    sys.modules[room_spec.name] = room
    room_spec.loader.exec_module(room)
    previous = sys.modules.get("room")
    sys.modules["room"] = room
    try:
        fixture_spec = importlib.util.spec_from_file_location("stage_room_pinned_fixture", repo / "fixture.py")
        if fixture_spec is None or fixture_spec.loader is None:
            raise RuntimeError("Could not load pinned upstream fixture.py.")
        fixture = importlib.util.module_from_spec(fixture_spec)
        fixture_spec.loader.exec_module(fixture)
    finally:
        if previous is None:
            sys.modules.pop("room", None)
        else:
            sys.modules["room"] = previous
    return room, fixture, hashes


def _chunk(kind: bytes, payload: bytes) -> bytes:
    body = kind + payload
    return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def _encode_rgb_png(width: int, height: int, rgb: bytes) -> bytes:
    if len(rgb) != width * height * 3:
        raise ValueError("RGB frame has the wrong byte count.")
    scanlines = b"".join(
        b"\x00" + rgb[y * width * 3:(y + 1) * width * 3]
        for y in range(height)
    )
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return (
        b"\x89PNG\r\n\x1a\n"
        + _chunk(b"IHDR", header)
        + _chunk(b"IDAT", zlib.compress(scanlines, level=2))
        + _chunk(b"IEND", b"")
    )


def _solid_png(width: int, height: int, rgb: tuple[int, int, int], accent: tuple[int, int, int]) -> bytes:
    out = bytearray(width * height * 3)
    for y in range(height):
        color = accent if 16 <= y < 22 else rgb
        row = bytes(color) * width
        out[y * width * 3:(y + 1) * width * 3] = row
    return _encode_rgb_png(width, height, bytes(out))


def _validate_png(data: bytes | None, source: str) -> bytes:
    if data is None:
        return _solid_png(640, 480, (16, 32, 47) if source == "A" else (31, 19, 43),
                          (48, 151, 174) if source == "A" else (198, 121, 81))
    if not isinstance(data, bytes):
        raise TypeError(f"Source {source} must be PNG bytes or None.")
    if len(data) > MAX_INPUT_BYTES:
        raise ValueError(f"Source {source} exceeds the 12 MiB input cap.")
    if len(data) < 33 or data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError(f"Source {source} must be a valid PNG image.")
    width, height = struct.unpack(">II", data[16:24])
    if not 1 <= width <= 1920 or not 1 <= height <= 1080:
        raise ValueError(f"Source {source} dimensions must be at most 1920x1080.")
    return data


class Studio:
    """Bounded 640x480 renderer consuming two independent PNG inputs.

    Inputs A and B are frame PNG bytes (each <= 1920x1080) or None for that
    source's slate. The actual upstream filtergraph runs one FFmpeg frame per
    call with one filter thread. A call is serialized; no background capture
    or unbounded queue exists.
    """

    def __init__(self, ffmpeg: str | None = None):
        self.room, self.fixture, self.source_hashes = _load_upstream()
        self.ffmpeg = ffmpeg or shutil.which("ffmpeg")
        if not self.ffmpeg:
            raise RuntimeError("FFmpeg is required on PATH.")
        version = subprocess.run(
            [self.ffmpeg, "-version"], check=True, capture_output=True, text=True,
            timeout=2.0,
        ).stdout.splitlines()[0]
        if f"version {PINNED['ffmpeg_version']}" not in version:
            raise RuntimeError(f"Expected FFmpeg {PINNED['ffmpeg_version']}; found {version!r}.")
        self.tv_rectangles = tuple(self.fixture.TVS)
        if len(self.tv_rectangles) != 2:
            raise RuntimeError("Pinned fixture must provide exactly two TV rectangles.")
        self._lock = threading.Lock()
        self._closed = False
        self._scratch = Path(__file__).resolve().parent / ".scratch"
        self._scratch.mkdir(mode=0o700, exist_ok=True)
        os.chmod(self._scratch, 0o700)

    def compose(self, a_bytes: bytes | None, b_bytes: bytes | None) -> bytes:
        """Compose one frame and return PNG bytes; calls are serialized and bounded."""
        if self._closed:
            raise RuntimeError("Studio is closed.")
        a = _validate_png(a_bytes, "A")
        b = _validate_png(b_bytes, "B")
        with self._lock:
            if self._closed:
                raise RuntimeError("Studio is closed.")
            started = time.monotonic()
            try:
                with tempfile.TemporaryDirectory(prefix="stage-", dir=self._scratch) as temp:
                    temp_path = Path(temp)
                    paths = (temp_path / "a.png", temp_path / "b.png")
                    for path, frame in zip(paths, (a, b)):
                        path.write_bytes(frame)
                        os.chmod(path, 0o600)
                    room_source = f"color={self.fixture.ROOM}:s={self.room.WIDTH}x{self.room.HEIGHT}:r={self.room.FPS},format=rgb24"
                    for tv in self.tv_rectangles:
                        room_source += (
                            f",drawbox=x={tv.x - 8}:y={tv.y - 8}:w={tv.width + 16}:"
                            f"h={tv.height + 16}:color={self.fixture.BEZEL}:t=fill"
                        )
                    fg_source = (
                        f"color=0x00ff00:s={self.room.WIDTH}x{self.room.HEIGHT}:r={self.room.FPS},format=rgb24"
                        f",drawbox=x=215:y=195:w=210:h=285:color={self.fixture.FOREGROUND}:t=fill"
                    )
                    command = [
                        self.ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin",
                        "-filter_complex_threads", "1",
                        "-f", "lavfi", "-i", room_source,
                        "-f", "lavfi", "-i", fg_source,
                        "-framerate", str(self.room.FPS), "-i", str(paths[0]),
                        "-framerate", str(self.room.FPS), "-i", str(paths[1]),
                        "-filter_complex", self.room.filtergraph(self.tv_rectangles),
                        "-map", "[out]", "-frames:v", "1", "-an", "-threads", "1",
                        "-c:v", "png", "-compression_level", "2", "-pix_fmt", "rgb24",
                        "-f", "image2pipe", "pipe:1",
                    ]
                    result = subprocess.run(
                        command, check=False, capture_output=True, timeout=READ_TIMEOUT_SECONDS,
                    )
                    if result.returncode:
                        raise RuntimeError(
                            "FFmpeg composition failed: " + result.stderr.decode("utf-8", "replace").strip()
                        )
                    if not result.stdout.startswith(b"\x89PNG\r\n\x1a\n"):
                        raise RuntimeError("FFmpeg returned no PNG composite.")
                    return result.stdout
            except subprocess.TimeoutExpired as exc:
                raise TimeoutError("FFmpeg exceeded the four-second frame budget.") from exc

    def close(self):
        self._closed = True

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        self.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="Compose two local PNG game frames into the game camera stage.")
    parser.add_argument("--a", required=True, help="Source A PNG path, or '-' for source A slate")
    parser.add_argument("--b", required=True, help="Source B PNG path, or '-' for source B slate")
    parser.add_argument("--out", required=True, type=Path, help="Output PNG path")
    args = parser.parse_args()
    try:
        a = None if args.a == "-" else Path(args.a).read_bytes()
        b = None if args.b == "-" else Path(args.b).read_bytes()
        with Studio() as studio:
            result = studio.compose(a, b)
        args.out.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        args.out.write_bytes(result)
        os.chmod(args.out, 0o600)
    except (OSError, RuntimeError, ValueError, TypeError, TimeoutError) as exc:
        print(f"stage compositor: {exc}", file=sys.stderr)
        return 2
    print(f"wrote {args.out} ({len(result)} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
