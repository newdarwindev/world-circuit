#!/usr/bin/env python3
"""Read-only equirectangular calibration and room-master QA."""

import argparse
import json
import math
import sys
from pathlib import Path

try:
    import numpy as np
    from PIL import Image
except ImportError as exc:
    raise SystemExit(f"verify.py requires the existing Pillow and NumPy install: {exc}")

WIDTH = 4096
HEIGHT = 2048
ARTISTS = ["owl", "cat", "beetle", "eagle", "ganesha", "lion", "bear", "frog", "panda", "otter", "tiger", "bat", "wolf", "fox", "leopard"]

# Kept as verifier constants rather than imported from grid.gd so the image
# expectations do not reuse the scene's coordinate conversion implementation.
FIDUCIALS = [
    ("center_minus_z", .5, .5, (255, 48, 48)),
    ("east_plus_x", .75, .5, (48, 255, 48)),
    ("west_minus_x", .25, .5, (48, 96, 255)),
    ("seam_u_004", .004, .5, (255, 224, 32)),
    ("seam_u_996", .996, .5, (255, 48, 224)),
    ("north_near_pole", .5, .006, (32, 240, 255)),
    ("south_near_pole", .5, .994, (255, 128, 32)),
    ("horizon_u_125", .125, .5, (176, 64, 255)),
    ("horizon_u_375", .375, .5, (32, 192, 128)),
    ("horizon_u_625", .625, .5, (255, 112, 176)),
    ("horizon_u_875", .875, .5, (128, 224, 48)),
    ("upper_east", .75, .375, (48, 144, 255)),
    ("upper_west", .25, .375, (255, 176, 48)),
    ("lower_east", .75, .625, (144, 255, 64)),
    ("lower_west", .25, .625, (64, 208, 240)),
]


def load_rgb(path: Path):
    with Image.open(path) as source:
        image = source.convert("RGBA")
        return np.asarray(image, dtype=np.uint8)


def expected_xy(u, v):
    # Texture coordinates address texel centers: normalized coordinate * size - 0.5.
    return u * WIDTH - 0.5, v * HEIGHT - 0.5


def color_centroid(rgb, color, tolerance):
    target = np.asarray(color, dtype=np.int16)
    diff = np.abs(rgb[:, :, :3].astype(np.int16) - target)
    mask = np.max(diff, axis=2) <= tolerance
    ys, xs = np.nonzero(mask)
    if len(xs) == 0:
        return None, 0
    return (float(xs.mean()), float(ys.mean())), int(len(xs))


def wrapped_dx(x1, x2):
    raw = abs(x1 - x2)
    return min(raw, WIDTH - raw)


def verify_grid(path, tolerance_px, color_tolerance):
    errors = []
    result = {"path": str(path), "markers": [], "width": 0, "height": 0}
    if not path.is_file():
        return result, [f"missing synthetic/rendered calibration PNG: {path}"]
    rgba = load_rgb(path)
    h, w = rgba.shape[:2]
    result.update({"width": w, "height": h, "alpha_min": int(rgba[:, :, 3].min()), "alpha_max": int(rgba[:, :, 3].max())})
    if (w, h) != (WIDTH, HEIGHT):
        errors.append(f"calibration PNG dimensions are {w}x{h}, expected {WIDTH}x{HEIGHT}")
        return result, errors
    observed = {}
    for name, u, v, color in FIDUCIALS:
        center, area = color_centroid(rgba, color, color_tolerance)
        ex, ey = expected_xy(u, v)
        item = {"id": name, "expected_uv": [u, v], "expected_xy": [ex, ey], "observed_xy": list(center) if center else None, "matching_pixel_count": area}
        if center is None:
            errors.append(f"fiducial {name} color {color} was not found")
            item["error_px"] = None
        else:
            dx = wrapped_dx(center[0], ex)
            dy = abs(center[1] - ey)
            error = math.hypot(dx, dy)
            item["error_px"] = error
            observed[name] = center
            if error > tolerance_px:
                errors.append(f"fiducial {name} is {error:.3f}px from expected location (limit {tolerance_px:.3f}px)")
        result["markers"].append(item)
    if all(k in observed for k in ("center_minus_z", "east_plus_x", "west_minus_x")):
        cx = observed["center_minus_z"][0]
        if not (observed["west_minus_x"][0] < cx < observed["east_plus_x"][0]):
            errors.append("horizontal handedness failed: -X, -Z, +X did not map left-to-right")
    if all(k in observed for k in ("upper_east", "east_plus_x", "lower_east")):
        if not (observed["upper_east"][1] < observed["east_plus_x"][1] < observed["lower_east"][1]):
            errors.append("vertical handedness failed: upper, horizon, lower fiducials are not top-to-bottom")
    if all(k in observed for k in ("seam_u_004", "seam_u_996")):
        a, b = observed["seam_u_004"][0], observed["seam_u_996"][0]
        if not (a < WIDTH * .1 and b > WIDTH * .9):
            errors.append("horizontal wrap failed: near-seam fiducials did not land on opposite image edges")
        expected_sep = wrapped_dx(a, b)
        result["near_seam_wrapped_separation_px"] = expected_sep
        if abs(expected_sep - .008 * WIDTH) > tolerance_px * 2:
            errors.append(f"near-seam pair separation is {expected_sep:.3f}px, expected {0.008 * WIDTH:.3f}px across wrap")
    return result, errors


def uv_direction(u, v):
    lon = ((1.0 - u) % 1.0) * (2.0 * math.pi)
    lat = (0.5 - v) * math.pi
    c = math.cos(lat)
    return (math.sin(lon) * c, math.sin(lat), math.cos(lon) * c)


def face_projection(direction, forward, up, face_fov):
    # Camera right = forward x up. This independently models each square face.
    cross = (forward[1] * up[2] - forward[2] * up[1],
             forward[2] * up[0] - forward[0] * up[2],
             forward[0] * up[1] - forward[1] * up[0])
    depth = sum(direction[i] * forward[i] for i in range(3))
    if depth <= 0.0:
        return None
    local_x = sum(direction[i] * cross[i] for i in range(3)) / depth
    local_y = sum(direction[i] * up[i] for i in range(3)) / depth
    scale = 2.0 * math.tan(math.radians(face_fov) * .5)
    return ((.5 + local_x / scale) * 2048 - .5,
            (.5 - local_y / scale) * 2048 - .5)


def verify_faces(directory, tolerance_px, color_tolerance, camera_meta_path=None):
    errors = []
    face_size = 2048
    face_fov = 90.1120147705078
    if camera_meta_path and camera_meta_path.is_file():
        meta = json.loads(camera_meta_path.read_text())
        face_size = int(meta.get("cube_face_px", face_size))
        face_fov = float(meta.get("fov_degrees", face_fov))
    orientations = {
        "north": ((0., 0., -1.), (0., 1., 0.)),
        "east": ((1., 0., 0.), (0., 1., 0.)),
        "south": ((0., 0., 1.), (0., 1., 0.)),
        "west": ((-1., 0., 0.), (0., 1., 0.)),
        "top": ((0., 1., 0.), (0., 0., 1.)),
        "bottom": ((0., -1., 0.), (0., 0., -1.)),
    }
    assignments = {
        "north": ["center_minus_z"],
        "east": ["east_plus_x"],
        "south": ["seam_u_004", "seam_u_996"],
        "west": ["west_minus_x"],
        "top": ["north_near_pole"],
        "bottom": ["south_near_pole"],
    }
    by_name = {record[0]: record for record in FIDUCIALS}
    report = {"directory": str(directory), "face_size": face_size, "face_fov_degrees": face_fov, "faces": []}
    color_tol = color_tolerance
    for face, (forward, up) in orientations.items():
        path = directory / f"grid-{face}.png"
        if not path.is_file():
            errors.append(f"missing cube face image: {path}")
            report["faces"].append({"face": face, "path": str(path), "markers": []})
            continue
        rgba = load_rgb(path)
        h, w = rgba.shape[:2]
        face_row = {"face": face, "path": str(path), "width": w, "height": h, "markers": []}
        if (w, h) != (face_size, face_size):
            errors.append(f"cube face {path.name} is {w}x{h}, expected {face_size}x{face_size}")
            report["faces"].append(face_row)
            continue
        for marker_id in assignments[face]:
            _, u, v, color = by_name[marker_id]
            expected = face_projection(uv_direction(u, v), forward, up, face_fov)
            center, area = color_centroid(rgba, color, color_tol)
            marker = {"id": marker_id, "expected_xy": list(expected), "observed_xy": list(center) if center else None, "matching_pixel_count": area}
            if center is None:
                errors.append(f"cube face {face} is missing expected fiducial {marker_id}")
                marker["error_px"] = None
            else:
                error = math.hypot(center[0] - expected[0], center[1] - expected[1])
                marker["error_px"] = error
                if error > tolerance_px:
                    errors.append(f"cube face {face} fiducial {marker_id} is {error:.3f}px from expected (limit {tolerance_px:.3f}px)")
            face_row["markers"].append(marker)
        report["faces"].append(face_row)
    return report, errors


def max_run(bits):
    longest = current = 0
    for value in bits:
        if value:
            current += 1
            longest = max(longest, current)
        else:
            current = 0
    return longest


def verify_room(path):
    errors = []
    result = {"path": str(path)}
    if not path.is_file():
        return result, [f"missing room master: {path}"]
    rgba = load_rgb(path)
    h, w = rgba.shape[:2]
    if (w, h) != (WIDTH, HEIGHT):
        errors.append(f"room master {path.name} is {w}x{h}, expected {WIDTH}x{HEIGHT}")
        return {"path": str(path), "width": w, "height": h}, errors

    alpha = rgba[:, :, 3]
    rgb = rgba[:, :, :3]
    transparent = alpha == 0
    near_pole_rows = 16
    top = rgb[:near_pole_rows]
    bottom = rgb[-near_pole_rows:]
    top_nonblack = int(np.count_nonzero(np.any(top != 0, axis=2)))
    bottom_nonblack = int(np.count_nonzero(np.any(bottom != 0, axis=2)))
    top_unique = int(np.unique(top.reshape(-1, 3), axis=0).shape[0])
    bottom_unique = int(np.unique(bottom.reshape(-1, 3), axis=0).shape[0])
    black = np.all(rgb == 0, axis=2)
    blank_rows = np.flatnonzero(np.mean(black, axis=1) >= 0.999).tolist()
    blank_cols = np.flatnonzero(np.mean(black, axis=0) >= 0.999).tolist()
    max_black_h = max((max_run(row.tolist()) for row in black), default=0)
    max_black_v = max((max_run(col.tolist()) for col in black.T), default=0)
    edge_delta = np.abs(rgb[:, 0, :].astype(np.int16) - rgb[:, -1, :].astype(np.int16))
    result.update({
        "width": w, "height": h,
        "transparent_pixels": int(np.count_nonzero(transparent)),
        "top_16_rows_nonblack_pixels": top_nonblack,
        "bottom_16_rows_nonblack_pixels": bottom_nonblack,
        "top_16_rows_unique_rgb": top_unique,
        "bottom_16_rows_unique_rgb": bottom_unique,
        "black_rows_over_99_9_percent": blank_rows,
        "black_columns_over_99_9_percent": blank_cols,
        "longest_exact_black_run_horizontal_px": max_black_h,
        "longest_exact_black_run_vertical_px": max_black_v,
        "seam_column_abs_rgb_delta_mean": float(edge_delta.mean()),
        "seam_column_abs_rgb_delta_p95": float(np.percentile(edge_delta, 95)),
    })
    if transparent.any():
        errors.append(f"room master {path.name} contains {int(transparent.sum())} fully transparent pixels")
    for label, nonblack, unique in (("top", top_nonblack, top_unique), ("bottom", bottom_nonblack, bottom_unique)):
        if nonblack == 0 or unique <= 1:
            errors.append(f"room master {path.name} has a blank/unvarying {label} pole band")
    if blank_rows:
        errors.append(f"room master {path.name} has full-width near-black gap row(s): {blank_rows[:16]}")
    if blank_cols:
        errors.append(f"room master {path.name} has full-height near-black gap column(s): {blank_cols[:16]}")
    return result, errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--grid", type=Path, help="rendered 4096x2048 calibration-grid PNG")
    parser.add_argument("--faces", type=Path, help="directory containing grid-north/east/south/west/top/bottom.png")
    parser.add_argument("--rooms", type=Path, help="directory containing 15 <animal>.png room masters")
    parser.add_argument("--out", type=Path, help="write JSON report to this path")
    parser.add_argument("--tolerance-px", type=float, default=1.0)
    parser.add_argument("--color-tolerance", type=int, default=0, help="per-channel RGB tolerance for fiducial mask; 0 uses exact high-contrast marker RGB")
    args = parser.parse_args()
    if not args.grid and not args.rooms and not args.faces:
        parser.error("provide --grid, --faces, and/or --rooms")
    report = {"schema": "wc-panorama-qa/1", "target_size": [WIDTH, HEIGHT], "pixel_tolerance": args.tolerance_px,
              "coordinate_convention": "x=u*width-0.5, y=v*height-0.5; x wraps modulo width", "grid": None, "rooms": [], "errors": []}
    if args.grid:
        report["grid"], found = verify_grid(args.grid, args.tolerance_px, args.color_tolerance)
        report["errors"].extend(found)
    if args.faces:
        camera_meta = args.faces / "camera.json"
        report["cube_faces"], found = verify_faces(args.faces, args.tolerance_px, args.color_tolerance, camera_meta)
        report["errors"].extend(found)
    if args.rooms:
        for animal in ARTISTS:
            item, found = verify_room(args.rooms / f"{animal}.png")
            item["animal"] = animal
            report["rooms"].append(item)
            report["errors"].extend(found)
    rendered = json.dumps(report, indent=2) + "\n"
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(rendered)
    print(rendered, end="")
    return 1 if report["errors"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
