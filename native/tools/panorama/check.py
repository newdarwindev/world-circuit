"""Offline audit of 15 closed static room models and viewer panoramas."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import sys

BASE = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(BASE / "tools"))
from check_assets import ACTORS, PROJECT, direct_glb, read, require, verify_file

FACES = ["north","east","south","west","top","bottom"]
TEST = BASE / "tests/panorama/calibration"
SHELLS = BASE / "art/panorama/shells"
SKIES = PROJECT / "skies"


def size(path):
    raw = path.read_bytes()
    if raw.startswith(b"\x89PNG\r\n\x1a\n"):
        return struct.unpack_from(">II", raw, 16)
    require(raw[:2] == b"\xff\xd8" and raw[-2:] == b"\xff\xd9", "jpeg signature")
    offset = 2
    while offset + 10 <= len(raw) and raw[offset] == 255:
        if raw[offset+1] in (192,193,194):
            h,w = struct.unpack_from(">HH",raw,offset+5)
            return w,h
        length = struct.unpack_from(">H",raw,offset+2)[0]
        require(length>=2, "jpeg marker")
        offset += length + 2
    raise ValueError("jpeg dimensions missing")


def poses(header, keys):
    require(header["schema"]=="wc-clean-sky/1" and header["issues"]==[], "capture failed")
    require(header["projection"]=="equirectangular" and header["size"]==[4096,2048], "projection")
    require([round(x,5) for x in header["eye"]]==[0.,1.39,2.716], "eye")
    require((header["forward"],header["east"],header["up"],header["yaw"])==("-Z","+X","+Y",0), "axes")
    require(header["axis_order"]==FACES and header["guard_px"]==2 and header["cube_face_px"]==2048, "guard band")
    verify_file(Path(__file__).with_name("latlong.gdshader"),header["shader"])
    rows = header["captures"]
    require([row["id"] for row in rows]==keys, "capture order")
    for row in rows:
        require([f["face"] for f in row["cube"]]==FACES, row["id"]+" face order")
        hashes = {f["rgb8_sha256"] for f in row["cube"]}
        require(len(hashes)==6 and all(re.fullmatch("[0-9a-f]{64}",h) for h in hashes), "cube digests")
    return rows


def audit(masters=None):
    scene = read(SHELLS/"report.json")
    require(scene["status"]=="PASS" and len(scene["rooms"])==15, "shell authoring report")
    models = {row["animal"]:row for row in scene["rooms"]}
    for group in (set(models),{p.stem for p in SHELLS.glob("*.glb")},{p.stem for p in SKIES.glob("*.jpg")}):
        require(group==set(ACTORS),"shell or image inventory")
    calibration = read(TEST/"report.json")
    require(not calibration["errors"] and calibration["pixel_tolerance"]==1, "calibration failed")
    grid = poses(read(TEST/"camera.json"),["grid"])[0]
    verify_file(TEST/"grid.png",grid["png"])
    marks = calibration["grid"]["markers"]
    require(len(marks)==15 and all(0<=m["error_px"]<=1 for m in marks), "15 fiducials")
    faces = calibration["cube_faces"]["faces"]
    require([f["face"] for f in faces]==FACES, "face probes")
    for face in faces:
        require(size(TEST/("grid-"+face["face"]+".png"))==(2048,2048), "probe size")
        require(face["markers"] and all(0<=m["error_px"]<=1 for m in face["markers"]), "face projection")
    quality = {row["animal"]:row for row in calibration["rooms"]}
    require(len(quality)==len(calibration["rooms"])==15, "room checks incomplete")
    captures = poses(read(SKIES/"camera.json"),ACTORS)
    for key in ("png","jpg","shell"):
        require(len({entry[key] for entry in captures})==len(ACTORS), key+" uniqueness")
    for row in captures:
        actor = row["id"]
        shell = SHELLS/(actor+".glb")
        meta = models[actor]
        require(verify_file(shell,row["shell"])==meta["sha256"], actor+" shell identity")
        doc, count, _ = direct_glb(shell)
        require(len(doc["meshes"])==len(doc["nodes"])==1 and not any(doc.get(k) for k in ("animations","skins","cameras")),actor+" moving content")
        require(meta["degenerate_triangles"]==0 and not meta["external_uris"], actor+" authoring")
        require(0<count==meta["triangles"]==row["stats"]["architecture"]["triangles"]<150000, actor+" triangle budget")
        image = SKIES/(actor+".jpg")
        verify_file(image,row["jpg"])
        require(size(image)==(4096,2048),actor+" delivery dimensions")
        details = quality[actor]
        require(not details["transparent_pixels"] and not details["black_rows_over_99_9_percent"]
                and not details["black_columns_over_99_9_percent"], actor+" uncovered regions")
        if masters:
            path = masters/(actor+".png")
            verify_file(path,row["png"])
            require(size(path)==(4096,2048), actor+" master dimensions")
    print("Calibrated 6 faces and 15 fiducials, verified 15 stationary shells and 15 viewer skies" +
          (" plus 15 lossless masters." if masters else "."))


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--masters",type=Path)
    audit(parser.parse_args().masters)
