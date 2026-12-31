#!/usr/bin/env python3
"""Deterministic structural and geometry checks for takes/lenses.json."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAP = ROOT / "project/takes/lenses.json"
EXPECTED = {"bat", "bear", "beetle", "cat", "eagle", "fox", "frog", "ganesha", "leopard", "lion", "otter", "owl", "panda", "tiger", "wolf"}


def point(value, label):
    assert isinstance(value, list) and len(value) == 2, f"{label}: expected [x,y]"
    x, y = value
    assert all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in value), f"{label}: coordinates must be numeric"
    assert 0 <= x < 1280 and 0 <= y < 720, f"{label}: point outside 1280x720: {value}"


def convex_quad(value, label):
    polygon(value, label, 4)
    assert len(value) == 4, f"{label}: quad must have four points"
    signs = []
    for i in range(4):
        a, b, c = value[i], value[(i + 1) % 4], value[(i + 2) % 4]
        cross = (b[0] - a[0]) * (c[1] - b[1]) - (b[1] - a[1]) * (c[0] - b[0])
        assert abs(cross) > 1e-6, f"{label}: degenerate corner sequence"
        signs.append(cross > 0)
    assert all(signs) or not any(signs), f"{label}: corners must form a convex clockwise/counterclockwise quad"


def polygon(value, label, minimum):
    assert isinstance(value, list) and len(value) >= minimum, f"{label}: too few vertices"
    for i, p in enumerate(value):
        point(p, f"{label}[{i}]")


def main():
    data = json.loads(MAP.read_text())
    assert data.get("version") == 1
    assert data.get("size") == [1280, 720]
    sources = data.get("sources")
    assert isinstance(sources, dict) and set(sources) == EXPECTED, "source names must match the 15 reels"
    for name, source in sources.items():
        corners = source.get("corners")
        assert corners == [] or (isinstance(corners, list) and len(corners) == 4), f"{name}: corners must be [] or four points"
        if corners:
            convex_quad(corners, f"{name}.corners")
        for i, poly in enumerate(source.get("occlusions", [])):
            polygon(poly, f"{name}.occlusions[{i}]", 3)
        assert isinstance(source.get("notes"), str) and source["notes"].strip(), f"{name}: notes required"
        keys = source.get("keyframes", [])
        assert isinstance(keys, list)
        frames = []
        for k, key in enumerate(keys):
            assert isinstance(key.get("frame"), int) and key["frame"] >= 0
            frames.append(key["frame"])
            convex_quad(key.get("corners", []), f"{name}.keyframes[{k}].corners")
            assert isinstance(key.get("occlusions"), list), f"{name}.keyframes[{k}]: occlusions must be a list"
            for i, poly in enumerate(key.get("occlusions", [])):
                polygon(poly, f"{name}.keyframes[{k}].occlusions[{i}]", 3)
        assert frames == sorted(set(frames)), f"{name}: keyframes must be strictly increasing"
        assert all(b - a <= 8 for a, b in zip(frames, frames[1:])), f"{name}: keyframe gap exceeds 8 frames"
    print(f"OK: {len(sources)} sources, coordinates in bounds, polygons valid, keyframes ordered")


if __name__ == "__main__":
    main()
