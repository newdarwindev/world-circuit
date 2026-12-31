"""Offline audit. Compare all exports against the builder's geometric measurements."""
import argparse
import hashlib
import json
import struct
from pathlib import Path

BASE = Path(__file__).resolve().parents[1]
PROJECT = BASE / "project"
GAMES = "portal-arcade zoo-shift game-mutation camera-tag world-anarchy windowball perspective-break director-cut".split()
ACTORS = "owl cat beetle eagle ganesha lion bear frog panda otter tiger bat wolf fox leopard".split()
GAME_SHA = "7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def verify_file(path, wanted):
    actual = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual != wanted:
        raise ValueError(path.relative_to(BASE).as_posix() + " digest mismatch")
    return actual


def direct_glb(path):
    with path.open("rb") as stream:
        sig, version, size, length, kind = struct.unpack("<4sIII4s", stream.read(20))
        if (sig, version, size, kind) != (b"glTF", 2, path.stat().st_size, b"JSON"):
            raise ValueError(path.name + " malformed GLB")
        doc = json.loads(stream.read(length).decode("utf-8"))
    if any("uri" in ref for ref in doc.get("images", []) + doc["buffers"]):
        raise ValueError(path.name + " external dependency")
    primitives = [p for mesh in doc["meshes"] for p in mesh["primitives"]]
    triangles = sum(doc["accessors"][p["indices"]]["count"] // 3 for p in primitives)
    if any(p.get("mode", 4) != 4 for p in primitives):
        raise ValueError(path.name + " non-triangular primitive")
    return doc, triangles, primitives


def require(condition, label):
    if not condition:
        raise ValueError(label)


def portrait_variant(actor, folder):
    directory = BASE / "art" / folder
    source = read(directory / "levels.json")["entries"][actor]
    export = read(directory / "portrait-export.json")
    verify_file(directory / "build.py", export["authoring_sha256"])
    require(export["sha256"] == source["source_sha256"], actor+" variant parent")
    verify_file(BASE / "tools/lod/build.py", source["builder_sha256"])
    reference = direct_glb(PROJECT / "cast" / (actor+".glb"))[0]
    names = [reference["nodes"][joint]["name"] for joint in reference["skins"][0]["joints"]]
    require(names == export["joint_names"], actor+" variant attachment names")
    result = []
    for i, name in enumerate(("cast", "lod1", "lod2")):
        path = PROJECT / "assets/variants" / name / (actor+".glb")
        row = source["source"] if not i else source["lods"][name]
        sha = verify_file(path, export["sha256"] if not i else row["sha256"])
        doc, triangles, parts = direct_glb(path)
        g = row["geometry"]
        require(g["triangles"] == triangles > 0, "variant face table")
        require(g["degenerate_triangles"] == g["weight_sum_outside_0_001"] == 0, "variant skin")
        require(all({"JOINTS_0","WEIGHTS_0","TEXCOORD_0"} <= set(p["attributes"]) for p in parts),
                "variant skin inputs")
        require(len(doc["skins"]) == 1 and set(names) == {doc["nodes"][j]["name"] for j in doc["skins"][0]["joints"]},
                "variant joint inventory " + name)
        clip = row["animations"][0]
        require(len(doc["animations"]) == 1 and clip["name"] == "Take" and abs(clip["duration_seconds"]-8)<1e-5, "variant clip")
        result.append(dict(level=name,sha256=sha,triangles=triangles,joints=len(names)))
    return result


def audit():
    verify_file(BASE / "bridge/World-Circuit.html", GAME_SHA)
    all_lods = read(BASE / "tools/lod/report.json")["entries"]
    summary = dict(schema="wc-assets/2", game=GAME_SHA, actors={}, previews={})
    for actor, folder in (("owl", "naturalist"), ("frog", "tree_frog")):
        summary[actor+"_portrait"] = portrait_variant(actor, folder)
    variants = PROJECT / "assets/variants"
    require({p.relative_to(variants).as_posix() for p in variants.rglob("*.glb")} ==
            {f"{level}/{actor}.glb" for level in ("cast","lod1","lod2") for actor in ("owl","frog")},
            "portrait variant inventory")
    fur = PROJECT / "assets/coats"
    index = read(fur / "index.json")
    require(index["schema"]=="wc-coat/1" and index["engine"]=="4.5.1", "groom format")
    coats = index["records"]
    require(set(coats)==set("lion tiger cat leopard bat wolf fox panda bear otter".split())
            == {file.stem for file in fur.glob("*.coat")}, "groom inventory")
    plates = {i["actor"]: i for i in read(PROJECT / "plates/manifest.json")["plates"]}
    reels = {i["actor"]: i for i in read(PROJECT / "reels/sources.json")}
    for group in (plates, reels, all_lods):
        require(sorted(group) == sorted(ACTORS), "Missing or unknown character")
    for actor in ACTORS:
        source = all_lods[actor]
        record = dict(levels=[])
        if actor in coats:
            coat = coats[actor]
            sha = verify_file(fur/(actor+".coat"), coat["sha256"])
            require(coat["parent"]==source["source_sha256"], actor+" stale coat")
            require(20000<=coat["triangles"]==sum(coat["groups"].values())<=25000, actor+" groom density")
            record["coating"] = dict(triangles=coat["triangles"], draws=1, sha256=sha)
        verify_file(BASE / "tools/lod/build.py", source["builder_sha256"])
        reel = reels[actor]
        require(plates[actor]["sha256"] == reel["r1_sha256"], actor + " reference mismatch")
        record["original_plate"] = verify_file(PROJECT / "plates" / (actor + ".jpg"), reel["r1_sha256"])
        record["film"] = verify_file(PROJECT / "reels" / (actor + ".ogv"), reel["sha256"])
        record["reference_identity"] = reel["identity"]
        record["room_triangles"] = direct_glb(PROJECT / "sets" / (actor + ".glb"))[1]
        for i, name in enumerate(("cast", "lod1", "lod2")):
            row = source["source"] if not i else source["lods"][name]
            path = PROJECT / name / (actor + ".glb")
            sha = verify_file(path, source["source_sha256"] if not i else row["sha256"])
            doc, triangles, primitives = direct_glb(path)
            g = row["geometry"]
            key = f"{actor} {name}"
            require(triangles == g["triangles"] and triangles > 0, key + " triangles")
            require(g["degenerate_triangles"] == g["weight_sum_outside_0_001"] == 0, key + " geometry")
            require(g["weight_vertices"] > 0 and len(doc["skins"]) == 1, key + " skin")
            require(all("TEXCOORD_0" in p["attributes"] for p in primitives), key + " UV")
            if actor in coats:
                for label in ("brushed facial fur","painted cornea"):
                    selected = [m for m in doc["materials"] if label in m.get("name","").lower()]
                    require(len(selected)==1, key+" missing "+label)
                    texture = selected[0]["pbrMetallicRoughness"]["baseColorTexture"]
                    image = doc["images"][doc["textures"][texture["index"]]["source"]]
                    require(texture.get("texCoord",0)==0 and "bufferView" in image, key+" embedded "+label)
                    require(doc["bufferViews"][image["bufferView"]]["byteLength"] > 1000, key+" empty paint")
            # The scribe's rigid parts follow joint nodes directly.
            parents = {child: i for i, n in enumerate(doc["nodes"]) for child in n.get("children", [])}
            targets = set(doc["skins"][0]["joints"])
            rigid = 0
            for node_id, obj in enumerate(doc["nodes"]):
                if "mesh" not in obj:
                    continue
                for part in doc["meshes"][obj["mesh"]]["primitives"]:
                    attrs = set(part["attributes"])
                    if "skin" in obj:
                        require(obj["skin"] == 0 and {"WEIGHTS_0", "JOINTS_0"} <= attrs, key + " skin")
                    else:
                        require(parents.get(node_id) in targets, key + " detached rigid part")
                        require(not attrs.intersection({"WEIGHTS_0", "JOINTS_0"}), key + " loose weights")
                        rigid += 1
            require(len(row["animations"]) == len(doc["animations"]) == 1, key + " clip")
            anim = row["animations"][0]
            require(anim["name"] == "Take" and abs(anim["duration_seconds"] - 8.0) < 1e-5, key + " duration")
            original_channels = set(source["source"]["animations"][0]["target_channels"])
            retained = set(anim["target_channels"])
            extra = sorted(retained - original_channels)
            require(original_channels.issubset(retained), key + " channel retention")
            if extra:
                require(actor == "ganesha" and extra == ["neutral_bone::rotation", "neutral_bone::scale", "neutral_bone::translation"], key + " new channels")
            require(len(doc["skins"][0]["joints"]) == source["source"]["skins"][0]["joints"], key + " joints")
            fraction = triangles / source["source"]["geometry"]["triangles"]
            require(abs(1 - fraction / (0.5 ** i)) <= 0.20, key + " ratio")
            record["levels"].append(dict(sha256=sha, detail=i, triangles=triangles, ratio=round(fraction, 5),
                                        joints=len(doc["skins"][0]["joints"]), primitives=len(primitives),
                                        tracks=anim["channels"], added_tracks=extra, weight_cases=g["weight_vertices"],
                                        rigid_on_joint=rigid, missing_uv=0, degenerate=0, bad_weights=0))
        summary["actors"][actor] = record
    previews = read(PROJECT / "highlights/index.json")
    require(previews["source_sha256"] == GAME_SHA, "game highlight revision")
    for item in previews["modes"]:
        require(item["source_sha256"] == GAME_SHA, "clip source")
        summary["previews"][item["mode_id"]] = verify_file(PROJECT / "highlights" / item["file"], item["sha256"])
    require(sorted(summary["previews"]) == sorted(GAMES), "game highlight set")
    summary["islands"] = {}
    art_a = read(BASE / "art/miniatures/manifest.json")
    expected = {x["id"]: x for x in art_a["islands"]}
    expected.update(read(BASE / "art/miniatures2/audit.json")["audit"])
    nodes = [["Leap"], ["Parcel"], ["Rule1","Rule2","Rule3"], ["Lens"],
             ["Flame"], ["Ball"], ["Compass"], ["Mimic","Strings"]]
    for mode, parts in zip(GAMES,nodes):
        path = PROJECT / "assets/islands" / (mode + ".glb")
        doc, triangles, primitives = direct_glb(path)
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        record = expected[mode]
        require(triangles == record["triangles"] and record["bytes"] == path.stat().st_size, mode + " model manifest")
        require("sha256" not in record or digest == record["sha256"], mode + " digest")
        require(not doc.get("cameras") and not doc.get("images"), mode + " dependencies")
        hinges = {n["name"]: n for n in doc["nodes"] if n.get("name") in parts}
        require(sorted(hinges) == sorted(parts), mode + " mechanical nodes")
        for name, pivot in hinges.items():
            require(pivot.get("scale",[1]*3) == [1]*3 and pivot.get("rotation",[0,0,0,1]) == [0,0,0,1], name + " local basis")
        summary["islands"][mode] = dict(triangles=triangles, sha256=digest, parts=parts, surfaces=len(primitives))
    summary["scope"] = "Direct GLB inventory and file digests. Geometry defects and weights use hash-matched Blender builder reports. Visual likeness, intentional openings and joint contacts need separate review."
    return summary


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--out", type=Path)
    args = p.parse_args()
    result = audit()
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print("Verified 45 actor exports, 6 portrait exports, 15 rooms, 15 reference pairs, 8 mechanical dioramas and 8 recorded gameplay previews.")
