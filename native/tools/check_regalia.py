#!/usr/bin/env python3
"""Verify shipped regalia GLBs against the checked-in offline provenance registry."""
import argparse
import hashlib
import json
import math
import struct
import sys
from pathlib import Path

BASE = Path(__file__).resolve().parents[1]
PROJECT = BASE / "project"
REGISTRY = BASE / "tests/regalia/registry.json"
DEGENERATE_EPSILON_SQUARED = 1e-20
CANONICAL_ACTORS = {"bat", "bear", "cat", "eagle", "fox", "frog", "ganesha", "lion", "owl", "panda", "tiger", "wolf"}
MATERIALS = {"Coat", "Shade", "Light", "Lining", "Trim", "Cord", "Toggle", "Brass", "Thread"}
PAW_MATERIALS = MATERIALS | {"Paw", "PawLight", "PawDark", "Pad", "Claw"}


def fail(msg):
    raise ValueError(msg)


def load_glb(path):
    data = path.read_bytes()
    if len(data) < 20:
        fail("short GLB")
    magic, version, declared = struct.unpack_from("<4sII", data)
    if magic != b"glTF" or version != 2 or declared != len(data):
        fail("invalid GLB header or length")
    offset, doc, binary = 12, None, b""
    while offset < len(data):
        if offset + 8 > len(data):
            fail("truncated GLB chunk header")
        size, kind = struct.unpack_from("<I4s", data, offset)
        offset += 8
        if offset + size > len(data):
            fail("truncated GLB chunk")
        chunk = data[offset:offset + size]
        offset += size
        if kind == b"JSON":
            if doc is not None:
                fail("duplicate JSON chunk")
            doc = json.loads(chunk.decode("utf-8").rstrip(" \t\r\n\0"))
        elif kind == b"BIN\0":
            if binary:
                fail("duplicate BIN chunk")
            binary = chunk
    if doc is None or offset != len(data):
        fail("missing JSON chunk or trailing bytes")
    def external_ref(value):
        if isinstance(value, dict):
            for key, child in value.items():
                if key.lower() in ("uri", "url") and isinstance(child, str):
                    return True
                if external_ref(child):
                    return True
        elif isinstance(value, list):
            return any(external_ref(child) for child in value)
        elif isinstance(value, str) and value.lower().startswith(("http:", "https:", "file:")):
            return True
        return False
    if external_ref(doc):
        fail("external URI or URL reference")
    for buf in doc.get("buffers", []):
        if "uri" in buf:
            fail("buffer has external URI")
        if buf.get("byteLength", 0) > len(binary):
            fail("buffer exceeds embedded BIN chunk")
    for image in doc.get("images", []):
        if "uri" in image or "bufferView" not in image:
            fail("image is external or not packed")
    for view in doc.get("bufferViews", []):
        if view.get("buffer", 0) != 0:
            fail("bufferView references missing buffer")
        if view.get("byteOffset", 0) + view.get("byteLength", 0) > len(binary):
            fail("bufferView exceeds embedded buffer")
    return data, doc, binary


COMPONENT = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2),
             5125: ("I", 4), 5126: ("f", 4)}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}


def accessor(doc, binary, idx):
    a = doc["accessors"][idx]
    if "sparse" in a or "bufferView" not in a:
        fail("sparse or viewless accessor unsupported")
    view = doc["bufferViews"][a["bufferView"]]
    fmt, width = COMPONENT[a["componentType"]]
    n = WIDTH[a["type"]]
    elem = width * n
    stride = view.get("byteStride", elem)
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    if stride < elem or start + max(0, a["count"] - 1) * stride + elem > len(binary):
        fail("accessor exceeds embedded buffer")
    rows = []
    for i in range(a["count"]):
        rows.append(struct.unpack_from("<" + fmt * n, binary, start + i * stride))
    return a, rows


def inspect(path):
    data, d, binary = load_glb(path)
    primitives = [p for m in d.get("meshes", []) for p in m.get("primitives", [])]
    triangles = degenerate = vertices = 0
    degenerate_samples = []
    uv = normals = 0
    for primitive_index, p in enumerate(primitives):
        if p.get("mode", 4) != 4 or "indices" not in p or "POSITION" not in p.get("attributes", {}):
            fail("primitive is not indexed triangles with positions")
        pa, pos = accessor(d, binary, p["attributes"]["POSITION"])
        vertices += len(pos)
        if pa.get("type") != "VEC3" or pa.get("componentType") != 5126:
            fail("POSITION is not float VEC3")
        if any(not math.isfinite(v) for row in pos for v in row):
            fail("non-finite position")
        if "min" not in pa or "max" not in pa or any(not math.isfinite(v) for v in pa["min"] + pa["max"]):
            fail("missing or non-finite bounds")
        attrs = p["attributes"]
        if "NORMAL" in attrs:
            na, ns = accessor(d, binary, attrs["NORMAL"])
            if na.get("type") != "VEC3" or any(not math.isfinite(v) for row in ns for v in row):
                fail("invalid or non-finite normals")
            normals += 1
        if "TEXCOORD_0" in attrs:
            ta, _ = accessor(d, binary, attrs["TEXCOORD_0"])
            if ta.get("type") != "VEC2":
                fail("invalid UV accessor")
            uv += 1
        ia, inds = accessor(d, binary, p["indices"])
        flat = [row[0] for row in inds]
        if ia.get("type") != "SCALAR" or ia.get("componentType") not in (5121, 5123, 5125) or len(flat) % 3:
            fail("invalid triangle index accessor")
        if any(i >= len(pos) for i in flat):
            fail("index outside vertex array")
        for j in range(0, len(flat), 3):
            a, b, c = (pos[flat[j + k]] for k in range(3))
            u = (b[0]-a[0], b[1]-a[1], b[2]-a[2]); v = (c[0]-a[0], c[1]-a[1], c[2]-a[2])
            x = u[1]*v[2]-u[2]*v[1]; y = u[2]*v[0]-u[0]*v[2]; z = u[0]*v[1]-u[1]*v[0]
            if x*x+y*y+z*z <= DEGENERATE_EPSILON_SQUARED:
                degenerate += 1
                if len(degenerate_samples) < 8:
                    degenerate_samples.append({"primitive": primitive_index, "triangle_in_primitive": j // 3,
                                               "cross_squared": x*x+y*y+z*z})
        triangles += len(flat) // 3
        if "material" in p and not 0 <= p["material"] < len(d.get("materials", [])):
            fail("invalid material index")
    for node in d.get("nodes", []):
        if "mesh" in node and not 0 <= node["mesh"] < len(d.get("meshes", [])):
            fail("invalid node mesh binding")
    return data, d, dict(triangles=triangles, vertices=vertices, degenerate_triangles=degenerate,
                         degenerate_samples=degenerate_samples, meshes=len(d.get("meshes", [])),
                         surfaces=len(primitives), materials=[m.get("name", "") for m in d.get("materials", [])],
                         uv_primitives=uv, normal_primitives=normals)


def audit():
    reg = json.loads(REGISTRY.read_text(encoding="utf-8"))
    if reg.get("schema") != "wc-regalia-registry/1":
        fail("unsupported registry schema")
    if set(reg.get("approved_portraits", {})) != CANONICAL_ACTORS:
        fail("approved portrait actor inventory mismatch")
    for actor, row in reg["approved_portraits"].items():
        if row.get("approval") != "Canonical portrait verified against Fleet S3 library" or len(row.get("sha256", "")) != 64 or not row.get("filename"):
            fail("invalid portrait approval record: " + actor)
    errors, rows = [], []
    shelf_manifest_path = BASE / "art/regalia/shelves/manifest.json"
    shelf_manifest = json.loads(shelf_manifest_path.read_text(encoding="utf-8"))
    shelf_rows = {row["actor"]: row for row in shelf_manifest.get("rooms", [])}
    expected_paths = set()
    for record in reg.get("assets", []):
        rel = record["path"]
        if rel in expected_paths or not (rel.startswith("assets/regalia/") or rel.startswith("assets/shelves/")):
            fail("duplicate or out-of-scope registry path")
        expected_paths.add(rel)
        path = PROJECT / rel
        try:
            data, doc, stats = inspect(path)
            digest = hashlib.sha256(data).hexdigest()
            checks = {"sha256": digest == record["sha256"], "bytes": len(data) == record["bytes"],
                      "triangles": stats["triangles"] == record["triangles"], "mesh_count": stats["meshes"] == record["meshes"],
                      "surface_count": stats["surfaces"] == record["surfaces"], "materials": stats["materials"] == record["materials"],
                      "uv_primitives": stats["uv_primitives"] == record["uv_primitives"],
                      "normal_primitives": stats["normal_primitives"] == record["normal_primitives"],
                      "degenerate_triangles": stats["degenerate_triangles"] == 0}
            name = Path(rel).stem
            if rel.startswith("assets/shelves/"):
                actor = name
                checks["shelf_binding"] = any(n.get("name") == actor + " regalia shelving" for n in doc.get("nodes", []))
                expected_shelf = shelf_rows.get(actor, {})
                checks["builder_manifest"] = (expected_shelf.get("sha256") == digest and
                    expected_shelf.get("bytes") == len(data) and expected_shelf.get("triangles") == stats["triangles"])
            elif name in ("coat", "left", "right", "owl-left", "owl-right", "eagle-left", "eagle-right", "frog-left", "frog-right", "elephant-left", "elephant-right"):
                needed = PAW_MATERIALS if name in ("left", "right", "frog-left", "frog-right", "elephant-left", "elephant-right") else MATERIALS
                checks["costume_bindings"] = needed.issubset(set(stats["materials"]))
            elif name == "ganesha-portrait":
                checks["portrait_bindings"] = {"CrownHead", "EyeL", "EyeR", "Curl"}.issubset(set(record["nodes"])) and {"CrownHead", "EyeL", "EyeR", "Curl"}.issubset({n.get("name", "") for n in doc.get("nodes", [])})
            rows.append({"path": rel, "sha256": digest, "triangles": stats["triangles"], "vertices": stats["vertices"],
                         "degenerate_triangles": stats["degenerate_triangles"], "degenerate_samples": stats["degenerate_samples"],
                         "bytes": len(data), "checks": checks})
            if not record.get("actors") or not set(record["actors"]).issubset(CANONICAL_ACTORS if rel.startswith("assets/regalia/") else set(shelf_rows)):
                errors.append({"path": rel, "failed": ["actor association"]})
            if not all(checks.values()):
                errors.append({"path": rel, "failed": sorted(k for k, v in checks.items() if not v)})
        except Exception as exc:
            errors.append({"path": rel, "failed": [str(exc)]})
    for folder in ("regalia", "shelves"):
        actual = {p.relative_to(PROJECT).as_posix() for p in (PROJECT / "assets" / folder).glob("*.glb")}
        wanted = {p for p in expected_paths if p.startswith("assets/" + folder + "/")}
        if actual != wanted:
            errors.append({"path": "assets/" + folder, "failed": ["inventory mismatch"]})
    source_checks = {}
    for rel, wanted in reg.get("sources", {}).items():
        path = BASE / rel.removeprefix("native/") if rel.startswith("native/") else BASE / rel
        source_checks[rel] = path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() == wanted
        if not source_checks[rel]:
            errors.append({"path": rel, "failed": ["authoring source digest mismatch"]})
    return {"schema": "wc-regalia-audit/1", "ok": not errors, "shelf_count": 15,
            "regalia_count": 12, "canonical_portrait_count": len(reg["approved_portraits"]),
            "assets": rows, "source_checks": source_checks, "errors": errors,
            "degenerate_threshold_squared": DEGENERATE_EPSILON_SQUARED}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    result = audit()
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps({k: result[k] for k in ("schema", "ok", "shelf_count", "regalia_count", "canonical_portrait_count", "errors")}))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
