"""Original seamless height, grain and reflectance maps. No source imagery.

Build with NumPy 2.0.2. The generated RGB PNGs are part of the source tree.
"""
from pathlib import Path
import hashlib
import json
import math
import struct
import zlib

import numpy as np

DEST = Path(__file__).resolve().parents[2] / "project" / "assets" / "surfaces"
N = 512
Y, X = np.mgrid[0:N, 0:N] / N
TAU = math.tau
rng = np.random.default_rng(216822)
report = {}


def png_chunk(key, items):
    data = key + items
    return struct.pack(">I", len(items)) + data + struct.pack(">I", zlib.crc32(data))


def publish(name, albedo, relief, finish):
    arr = np.stack([albedo, relief, finish], axis=-1)
    raw = np.round(np.clip(arr * .5 + .5, 0, 1) * 255).astype("u1")
    pixels = b"".join(b"\x00" + row.tobytes() for row in raw)
    header = struct.pack(">2I5B", N, N, 8, 2, 0, 0, 0)
    data = (b"\x89PNG\r\n\x1a\n" + png_chunk(b"IHDR", header)
            + png_chunk(b"IDAT", zlib.compress(pixels, 9)) + png_chunk(b"IEND", b""))
    (DEST / (name + ".png")).write_bytes(data)
    report[name] = {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def noise(nx, ny, x=X, y=Y):
    """Periodic Hermite interpolation over a seeded grid."""
    rnd = rng.normal(size=(ny, nx))
    sx, sy = x * nx, y * ny
    ix, iy = np.floor(sx).astype(int), np.floor(sy).astype(int)
    a, b = sx - ix, sy - iy
    a, b = a*a*(3-2*a), b*b*(3-2*b)
    up = rnd[iy % ny, ix % nx]*(1-a) + rnd[iy % ny, (ix+1) % nx]*a
    down = rnd[(iy+1) % ny, ix % nx]*(1-a) + rnd[(iy+1) % ny, (ix+1) % nx]*a
    return up*(1-b) + down*b


def normal(a):
    return (a - np.mean(a)) * .38 / max(.001, np.std(a))

def build():
    DEST.mkdir(parents=True, exist_ok=True)
    dust = noise(382, 382)
    tilt = Y + .021*noise(4, 6) + .008*noise(10, 8)
    long = noise(5, 135, X, tilt)
    rays = np.sin(TAU*(tilt*43 + .31*noise(4, 47, X, tilt)))
    slabs = noise(3, 14, X, tilt)
    grain = normal(.66*slabs + .49*long + .33*rays + .20*dust + .18*noise(23, 240, X, tilt))
    publish("walnut", grain, normal(.57*grain + .27*dust), normal(long + .7*rays))

    # Two-over-two twill. A raised thread alternates in both directions.
    u, v = 64*X, 64*Y
    weft = np.cos(TAU*u)
    warp = np.cos(TAU*v)
    weave = .5 + .5*np.tanh(2*np.sin(TAU*(u+v)/4.))
    felt = .55*noise(35, 44) + .5*noise(15, 16) + .38*dust
    fabric = normal((1-weave)*weft + weave*warp + .36*felt)
    publish("twill", normal(fabric+.56*felt), fabric, normal(felt+fabric))

    # Flow around tufts. Differing comb length and curl break the repetition.
    curl = X + .019*noise(4, 6) + .005*noise(11, 19)
    tufts = noise(35, 11, curl, Y)
    hairs = noise(243, 31, curl, Y)
    brush = normal(.67*tufts + .88*hairs + .26*dust + .22*noise(79, 14, curl, Y))
    publish("guard", brush, normal(hairs+brush), normal(tufts+hairs))

    # A continuous feather field. The shader folds this around each shaft.
    lanes = Y + .015*noise(6, 7)
    vanes = noise(12, 189, X, lanes)
    feather = normal(.51*noise(5, 47, X, lanes)+vanes+.16*dust)
    publish("down", feather, normal(2*vanes + feather), normal(vanes))
    hide = normal(.41*noise(17, 17)+.2*noise(55, 55)+.51*noise(155, 155)+.15*dust)
    publish("leather", hide, normal(hide + .26*dust), normal(hide - .45*dust))
    fleck = normal(.52*noise(7, 6)+.25*noise(40, 23)+noise(14, 215)+.2*dust)
    publish("brass", fleck, normal(.16*fleck+.55*dust), normal(fleck + .32*dust))
    path = Path(__file__).with_name("maps.json")
    path.write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    build()
