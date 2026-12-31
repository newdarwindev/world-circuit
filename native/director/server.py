"""Bounded, deterministic scene-control MCP server for the R1 director fixture."""
from __future__ import annotations

import copy
import hashlib
import json
import math
import re
import argparse
import os
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Literal

from mcp.server.fastmcp import FastMCP

ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "native/director/fixtures/owl.json"
OUTPUT_DIR: Path | None = None
ACTORS = {"ganesha", "owl", "lion", "bear", "cat", "frog", "panda", "otter", "eagle", "tiger", "bat", "wolf", "fox", "leopard", "beetle"}
MOTIONS = {"idle", "point", "settle"}
EMOTIONS = {"neutral", "focus", "delight", "concern"}
CAMERAS = {"A", "B"}
SYNTHETIC = {"mock-card": {"kind": "synthetic", "preview": False, "output": False}}
PROTOCOL = "director/1"
BLENDER_INSPECTOR = ROOT / "native/director/blender_inspect.py"
BLENDER_PROOF_SCRIPT = ROOT / "native/director/blender_render_proof.py"
BLENDER_JOB = ROOT / "native/tools/blender_job.py"
BLENDER_ACTORS = Literal["ganesha", "owl", "lion", "bear", "cat", "frog", "panda", "otter", "eagle", "tiger", "bat", "wolf", "fox", "leopard", "beetle"]

mcp = FastMCP("world-circuit-director", instructions="Offline deterministic scene edits for the allowlisted synthetic Owl fixture. No live sources or arbitrary files.")
take = json.loads(FIXTURE.read_text())
revision = 1
saved: dict[str, dict[str, Any]] = {}
permissions = copy.deepcopy(SYNTHETIC)
playback: dict[str, Any] = {"take_id": take["id"], "frame": 0}
preview_jobs: dict[str, dict[str, Any]] = {}
preview_sequence = 0


def _err(code: str, message: str) -> dict[str, Any]:
    return {"ok": False, "error": {"code": code, "message": message}, "revision": revision}


def _integer(value: Any, label: str, lo: int, hi: int) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or not lo <= value <= hi:
        raise ValueError(f"{label} must be an integer in [{lo}, {hi}]")
    return value


def _num(value: Any, label: str, lo: float, hi: float) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or not lo <= value <= hi:
        raise ValueError(f"{label} must be finite and in [{lo}, {hi}]")
    return float(value)


def _cue(t: dict[str, Any], frame: int, permission_state: dict[str, Any] | None = None, scope: str = "preview") -> dict[str, Any]:
    active = t["cuts"][0][1]
    for start, camera in t["cuts"]:
        if start <= frame:
            active = camera
        else:
            break
    pose = t["motion"][0][2]
    for start, end, name in t["motion"]:
        if start <= frame < end:
            pose = name
            break
    emotion, intensity = t["expression"][0][1:]
    expression_frame = t["expression"][0][0]
    for start, name, value in t["expression"]:
        if start <= frame:
            emotion, intensity = name, value
            expression_frame = start
        else:
            break
    boundaries = t["insetFrames"]
    inset_active = (any(v[0] == "mock-card" and v[6] == 1 for v in t["views"])
                    and len(boundaries) == 2 and boundaries[0] <= frame < boundaries[1])
    grants = (permission_state or permissions).get("mock-card", {})
    granted = bool(grants.get(scope, False))
    motion_config = t.get("motionConfig", {})
    expression_config = t.get("expressionOptions", {}).get(str(expression_frame), {})
    return {"frame": frame, "camera": active, "pose": pose, "emotion": emotion,
            "intensity": intensity, "inset": bool(inset_active and granted), "actor": t["actor"],
            "clip_time": round(frame / t["fps"][0] * t["fps"][1], 6),
            "media": "mock-card" if inset_active else None,
            "permission": "granted" if inset_active and granted else ("revoked" if inset_active else "not_used"),
            "permission_scope": scope, "preview_granted": bool(grants.get("preview", False)),
            "output_granted": bool(grants.get("output", False)),
            "speed": motion_config.get("speed", 1.0), "root_path": motion_config.get("root_path", "locked"),
            "contact": motion_config.get("contact", "none"), "eye_target": expression_config.get("eye_target", "eyes"),
            "blend_frames": expression_config.get("blend_frames", t.get("blendFrames", 8))}


def godot_sheet(t: dict[str, Any], permission_state: dict[str, Any] | None = None, save_id: str | None = None) -> dict[str, Any]:
    # Actor builders and author-facing camera triples use Blender's Z-up
    # coordinates. The exchange identifies Godot Y-up explicitly.
    cameras = copy.deepcopy(t["cameras"])
    for cam in cameras.values():
        for key in ("position", "target"):
            if key in cam:
                x, y, z = cam[key]
                cam[key] = [x, z, -y]
    return {"schema": "godot-cues/1", "camera_space": "godot-y-up", "take_id": save_id or t["id"], "source_take_id":t["id"], "fps": t["fps"],
            "frame_range": [0, 192], "end_exclusive": True, "cuts": t["cuts"],
            "inset_frames": t["insetFrames"], "media": "mock-card", "media_kind": "synthetic",
            "views": t["views"], "fit": t["fit"], "cameras": cameras,
            "permission_at_export": (permission_state or permissions).get("mock-card", {}).get("output", False),
            "cues": [_cue(t, f, permission_state, "output") for f in range(192)]}


def _effective_permissions(snapshot: dict[str, Any]) -> dict[str, Any]:
    """Saved approval is a record; current revocation always wins."""
    result = copy.deepcopy(snapshot)
    for media_id, item in result.items():
        current = permissions.get(media_id, {})
        for scope in ("preview", "output"):
            item[scope] = bool(item.get(scope, False) and current.get(scope, False))
    return result


def _validate_take(t: dict[str, Any]) -> list[str]:
    issues: list[str] = []
    if t.get("schema") != "take/1": issues.append("schema must remain take/1")
    if t.get("actor") not in ACTORS: issues.append("actor must be a catalog animal ID")
    if t.get("fps") != [24, 1]: issues.append("timebase is fixed at 24/1 fps")
    if t.get("frames") != [0, 192]: issues.append("take range is fixed at [0,192), 192 frames")
    if not isinstance(t.get("motion"), list) or not t["motion"]: issues.append("motion cues are required")
    else:
        prev = 0
        for cue in t["motion"]:
            if len(cue) != 3 or cue[2] not in MOTIONS: issues.append("motion uses an unknown preset"); break
            if cue[0] != prev or not (0 <= cue[0] < cue[1] <= 192): issues.append("motion ranges must be contiguous and cover the take"); break
            prev = cue[1]
        if prev != 192: issues.append("motion ranges must cover all 192 frames")
    if not isinstance(t.get("expression"), list) or not t["expression"]: issues.append("expression cues are required")
    else:
        prev = -1
        for cue in t["expression"]:
            if len(cue) != 3 or cue[1] not in EMOTIONS or not isinstance(cue[2], (int,float)) or not 0 <= cue[2] <= 1:
                issues.append("expression preset/intensity is invalid"); break
            if isinstance(cue[0], bool) or not isinstance(cue[0], int) or not prev < cue[0] < 192: issues.append("expression frames must be unique and ordered"); break
            prev = cue[0]
    cuts = t.get("cuts")
    if not isinstance(cuts, list) or not cuts or cuts[0][0] != 0: issues.append("cuts must start at frame zero")
    else:
        last = -1
        for c in cuts:
            if len(c) != 2 or c[1] not in CAMERAS or isinstance(c[0], bool) or not isinstance(c[0], int) or not 0 <= c[0] < 192 or c[0] <= last:
                issues.append("cuts require unique increasing frames and defined cameras"); break
            last = c[0]
    if not set(t.get("cameras", {})).issubset(CAMERAS): issues.append("camera ID is not catalogued")
    for camera, spec in t.get("cameras", {}).items():
        if not isinstance(spec.get("mm"), (int,float)) or not 18 <= spec["mm"] <= 120: issues.append("camera focal length must be in [18,120] mm")
        for vec_name in ("position", "target"):
            vec = spec.get(vec_name)
            if vec is not None and (not isinstance(vec, list) or len(vec) != 3 or any(not isinstance(v,(int,float)) or not math.isfinite(v) or abs(v)>100 for v in vec)):
                issues.append("camera position/target must be finite 3D points within 100 m")
        if "aspect" in spec and (not isinstance(spec["aspect"], (int,float)) or not 0.5 <= spec["aspect"] <= 3): issues.append("camera aspect out of range")
        if "safeMargin" in spec and (not isinstance(spec["safeMargin"], (int,float)) or not 0 <= spec["safeMargin"] <= 0.2): issues.append("camera safe margin out of range")
    if not isinstance(t.get("views"), list): issues.append("views must be a list")
    else:
        for view in t["views"]:
            if len(view) != 7: issues.append("view tuple must contain source,x,y,w,h,opacity,layer"); break
            src, x, y, w, h, alpha, layer = view
            if src != "program" and src not in SYNTHETIC: issues.append("view source is not approved synthetic media"); break
            if any(not isinstance(v, (int,float)) or not math.isfinite(v) for v in (x,y,w,h,alpha)): issues.append("view geometry must be finite"); break
            if x < 0 or y < 0 or w <= 0 or h <= 0 or x+w > 1 or y+h > 1 or not 0 <= alpha <= 1 or isinstance(layer,bool) or not isinstance(layer,int):
                issues.append("view bounds, opacity or layer is invalid"); break
    return issues


def _load_saved() -> None:
    if OUTPUT_DIR is None or not OUTPUT_DIR.is_dir():
        return
    for candidate in OUTPUT_DIR.glob("*.take.json"):
        if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,47}\.take\.json", candidate.name):
            continue
        try:
            record = json.loads(candidate.read_text())
            digest = record.pop("sha256")
            actual = hashlib.sha256(json.dumps(record, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
            if digest != actual or record.get("protocol") != PROTOCOL or _validate_take(record.get("take", {})):
                continue
            record["sha256"] = digest
            saved[candidate.name.removesuffix(".take.json")] = record
        except (OSError, ValueError, TypeError, KeyError, json.JSONDecodeError):
            continue


def _configure_output_dir(raw: str | None) -> None:
    global OUTPUT_DIR
    OUTPUT_DIR = None
    if not raw:
        return
    candidate = Path(raw).expanduser()
    if not candidate.is_absolute():
        candidate = ROOT / candidate
    try:
        resolved = candidate.resolve(strict=True)
    except OSError as exc:
        raise ValueError("output directory must already exist") from exc
    if not resolved.is_dir():
        raise ValueError("output path must be a directory")
    protected = (ROOT / "native/director/fixtures").resolve(strict=True)
    if resolved == protected or protected in resolved.parents:
        raise ValueError("output directory may not be the source fixture directory or one of its children")
    OUTPUT_DIR = resolved


def _apply_ops(base: dict[str, Any], ops: list[dict[str, Any]]) -> tuple[dict[str, Any], list[str]]:
    work = copy.deepcopy(base)
    issues: list[str] = []
    for i, op in enumerate(ops):
        if not isinstance(op, dict): issues.append(f"operation {i} must be an object"); continue
        kind = op.get("op")
        try:
            if kind == "actor.motion":
                actor = op.get("actor", work["actor"])
                if actor not in ACTORS: raise ValueError("actor must be a lowercase catalog animal ID")
                start = _integer(op.get("start"), "start", 0, 191); end = _integer(op.get("end"), "end", 1, 192)
                pose = op.get("pose")
                if pose not in MOTIONS or end <= start: raise ValueError("unknown pose or empty range")
                work["actor"] = actor
                work["motion"] = [[start, end, pose]]
                if start: work["motion"].insert(0, [0, start, "idle"])
                if end < 192: work["motion"].append([end, 192, "settle"])
                path = op.get("root_path", "locked")
                contact = op.get("contact", "none")
                if path not in {"locked", "desk-slide-v1"} or contact not in {"none", "table", "card"}: raise ValueError("root path/contact target is not in the catalog")
                work["motionConfig"] = {"speed":_num(op.get("speed",1),"speed",0.1,4), "root_path":path, "contact":contact}
            elif kind == "actor.emotion":
                actor = op.get("actor", work["actor"]); frame = _integer(op.get("frame"), "frame", 0, 191)
                emotion = op.get("emotion"); intensity = _num(op.get("intensity"), "intensity", 0, 1)
                if actor not in ACTORS or emotion not in EMOTIONS: raise ValueError("actor or emotion is not in the catalog")
                work["actor"] = actor
                work["expression"] = [e for e in work["expression"] if e[0] != frame] + [[frame, emotion, intensity]]
                work["expression"].sort(key=lambda e:e[0])
                eye_target = op.get("eye_target", "eyes")
                if eye_target not in {"eyes", "card", "desk"}: raise ValueError("eye target is not in the catalog")
                options = work.setdefault("expressionOptions", {})
                options[str(frame)] = {"eye_target":eye_target, "blend_frames":_integer(op.get("blend_frames",8),"blend_frames",0,48)}
            elif kind == "camera.frame":
                camera = op.get("camera"); lens = _num(op.get("mm"), "mm", 18, 120); aim = op.get("aim")
                if camera not in CAMERAS or aim not in {"eyes", "card"}: raise ValueError("camera or aim is not in the catalog")
                spec = {"mm": lens, "aim": aim}
                for field in ("position", "target"):
                    if field in op:
                        vec = op[field]
                        if not isinstance(vec,list) or len(vec)!=3: raise ValueError(f"{field} must be a 3-number array")
                        spec[field] = [_num(v,field,-100,100) for v in vec]
                if "aspect" in op: spec["aspect"] = _num(op["aspect"],"aspect",0.5,3)
                if "safe_margin" in op: spec["safeMargin"] = _num(op["safe_margin"],"safe_margin",0,0.2)
                work["cameras"][camera].update(spec)
            elif kind == "camera.path":
                camera = op.get("camera"); path = op.get("path")
                if camera not in CAMERAS or path not in {"locked", "desk-slide-v1"}: raise ValueError("camera/path is not in the catalog")
                work["cameras"][camera]["path"] = path
                work["cameras"][camera]["ease"] = op.get("ease", "smooth")
                if work["cameras"][camera]["ease"] not in {"linear", "smooth", "ease-in", "ease-out"}: raise ValueError("camera ease is not in the catalog")
                work["cameras"][camera]["roll"] = _num(op.get("roll",0),"roll",-45,45)
                work["cameras"][camera]["focusM"] = [_num(v,"focusM",0.1,100) for v in op.get("focus_m", work["cameras"][camera].get("focusM",[1.0,1.0]))]
                if len(work["cameras"][camera]["focusM"]) != 2: raise ValueError("focus_m must contain two distances")
                work["cameras"][camera]["fStop"] = _num(op.get("f_stop",work["cameras"][camera].get("fStop",4)),"f_stop",1.2,22)
            elif kind == "edit.cut":
                frame = _integer(op.get("frame"), "frame", 0, 191); camera = op.get("camera")
                if camera not in CAMERAS: raise ValueError("camera is not in the catalog")
                work["cuts"] = [c for c in work["cuts"] if c[0] != frame] + [[frame, camera]]
                work["cuts"].sort(key=lambda c:c[0])
            elif kind == "view.compose":
                source = op.get("source"); rect = op.get("rect"); opacity = _num(op.get("opacity"), "opacity", 0, 1); layer = _integer(op.get("layer"), "layer", 0, 8)
                if source != "mock-card" or not isinstance(rect, list) or len(rect) != 4: raise ValueError("only the synthetic mock-card source and [x,y,w,h] are allowed")
                x,y,w,h = [_num(v,"rect",0,1) for v in rect]
                if x+w > 1 or y+h > 1 or w == 0 or h == 0: raise ValueError("view rectangle must fit normalized frame")
                fit = op.get("fit",work.get("fit","contain"))
                if fit not in {"contain", "cover"}: raise ValueError("fit mode must be contain or cover")
                work["fit"] = fit
                work["views"] = [v for v in work["views"] if v[0] != source] + [[source,x,y,w,h,opacity,layer]]
            else:
                raise ValueError("unknown operation; use actor.motion, actor.emotion, camera.frame, camera.path, edit.cut or view.compose")
        except (ValueError, TypeError, KeyError) as exc:
            issues.append(f"operation {i}: {exc}")
    issues.extend(_validate_take(work))
    return work, issues


@mcp.tool()
def scene_describe() -> dict[str, Any]:
    """List bounded actor, motion, emotion, camera, synthetic media and current revision IDs."""
    take_digest = hashlib.sha256(json.dumps(take, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    return {"protocol": PROTOCOL, "revision": revision, "actors": sorted(ACTORS), "motions": sorted(MOTIONS),
            "emotions": sorted(EMOTIONS), "cameras": sorted(CAMERAS), "media": [{"id": k, **v} for k,v in permissions.items()],
            "take_id": take["id"], "saved_take_ids": sorted(saved), "draft_sha256":take_digest}


@mcp.tool()
def scene_transaction(operations_json: str, expected_revision: int, commit: bool = False) -> dict[str, Any]:
    """Validate an atomic JSON operation array; commit only if every cue passes and revision matches."""
    global take, revision
    try:
        ops = json.loads(operations_json)
        if not isinstance(ops, list) or not ops: return _err("invalid_operations", "operations_json must encode a non-empty array")
        if expected_revision != revision: return _err("stale_revision", f"expected {expected_revision}, current {revision}")
        proposal, issues = _apply_ops(take, ops)
        if issues: return {"ok": False, "error": {"code": "validation_failed", "issues": issues}, "revision": revision, "committed": False}
        if commit:
            take = proposal; revision += 1
        return {"ok": True, "committed": commit, "revision": revision, "take": proposal,
                "sample_frames": [_cue(proposal, f) for f in (0,72,120,191)]}
    except (json.JSONDecodeError, TypeError) as exc:
        return _err("invalid_json", str(exc))


@mcp.tool()
def source_permission(source_id: str, scope: str, action: str) -> dict[str, Any]:
    """Grant or revoke preview/output permission for the synthetic mock-card only; revocation gates future cues."""
    if source_id not in SYNTHETIC: return _err("source_not_allowed", "only synthetic source mock-card is supported")
    if scope not in {"preview", "output"} or action not in {"grant", "revoke"}: return _err("invalid_permission", "scope is preview/output and action is grant/revoke")
    permissions.setdefault(source_id, {"kind":"synthetic", "preview":False, "output":False})[scope] = action == "grant"
    return {"ok": True, "source_id": source_id, "kind":"synthetic", "scope":scope, "granted":action == "grant", "revision":revision}


@mcp.tool()
def take_save(take_id: str) -> dict[str, Any]:
    """Save an immutable deterministic snapshot under the launch-configured output directory."""
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,47}", take_id): return _err("invalid_take_id", "take ID must be lowercase letters, digits and hyphens")
    if OUTPUT_DIR is None: return _err("output_dir_required", "launch the stdio server with --output-dir or DIRECTOR_OUTPUT_DIR before saving")
    target = OUTPUT_DIR / f"{take_id}.take.json"
    if take_id in saved or target.exists(): return _err("immutable_take", "saved take IDs cannot be overwritten")
    snap = {"protocol":PROTOCOL, "revision":revision, "take":copy.deepcopy(take), "permissions":copy.deepcopy(permissions)}
    digest = hashlib.sha256(json.dumps(snap, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    snap["sha256"] = digest
    try:
        with target.open("x", encoding="utf-8") as stream:
            stream.write(json.dumps(snap, indent=2) + "\n")
    except FileExistsError:
        return _err("immutable_take", "saved take IDs cannot be overwritten")
    saved[take_id] = snap
    return {"ok":True, "take_id":take_id, "filename":target.name, "sha256":digest, "revision":revision, "immutable":True}


@mcp.tool()
def take_replay(take_id: str, frame: int = 0) -> dict[str, Any]:
    """Replay a saved in-memory take with inference disabled, optionally seeking to a frame."""
    if take_id == take["id"]: record = {"take":take, "permissions":permissions}
    else: record = saved.get(take_id)
    if record is None: return _err("take_not_found", "take ID is not in this server's approved saved set")
    try: frame = _integer(frame, "frame", 0, 191)
    except ValueError as exc: return _err("invalid_frame", str(exc))
    playback.update({"take_id":take_id, "frame":frame})
    return {"ok":True, "take_id":take_id, "frame":frame, "inference":"disabled", "cue":_cue(record["take"], frame, _effective_permissions(record["permissions"]))}


@mcp.tool()
def take_seek(frame: int) -> dict[str, Any]:
    """Seek within the currently selected deterministic take (frame range 0..191)."""
    try: frame = _integer(frame, "frame", 0, 191)
    except ValueError as exc: return _err("invalid_frame", str(exc))
    record = saved.get(playback["take_id"]) if playback["take_id"] != take["id"] else {"take":take,"permissions":permissions}
    playback["frame"] = frame
    return {"ok":True, "take_id":playback["take_id"], "frame":frame, "cue":_cue(record["take"], frame, _effective_permissions(record["permissions"]))}


@mcp.tool()
def preview_range(start: int, end: int) -> dict[str, Any]:
    """Return a bounded deterministic cue preview for [start,end); no render job or external app is started."""
    try:
        start = _integer(start, "start", 0, 191)
        end = _integer(end, "end", 1, 192)
        if end <= start: raise ValueError("end must be greater than start")
    except ValueError as exc:
        return _err("invalid_range", str(exc))
    return {"ok":True, "take_id":take["id"], "range":[start,end], "end_exclusive":True,
            "cues":[_cue(take, f, permissions) for f in range(start,end)]}


@mcp.tool()
def preview_start(start: int, end: int) -> dict[str, Any]:
    """Queue a deterministic cue-range preview; this control model starts no renderer or external process."""
    global preview_sequence
    try:
        start = _integer(start, "start", 0, 191)
        end = _integer(end, "end", 1, 192)
        if end <= start: raise ValueError("end must be greater than start")
    except ValueError as exc:
        return _err("invalid_range", str(exc))
    preview_sequence += 1
    preview_id = f"preview-{preview_sequence:04d}"
    preview_jobs[preview_id] = {"preview_id":preview_id, "range":[start,end], "progress":0, "status":"queued"}
    return {"ok":True, **preview_jobs[preview_id]}


@mcp.tool()
def preview_advance(preview_id: str, frames: int) -> dict[str, Any]:
    """Advance the deterministic preview state by a bounded number of frames for preview clients."""
    job = preview_jobs.get(preview_id)
    if job is None: return _err("preview_not_found", "preview ID is not active in this server")
    if job["status"] not in {"queued", "running"}:
        return {"ok":False, "error":{"code":"preview_terminal", "message":"terminal preview state cannot advance"}, **job}
    try:
        frames = _integer(frames, "frames", 1, 192)
        remaining = job["range"][1] - job["range"][0] - job["progress"]
        if frames > remaining: raise ValueError("advance cannot exceed the remaining frame count")
    except ValueError as exc:
        return {"ok":False, "error":{"code":"invalid_advance", "message":str(exc)}, **job}
    job["progress"] += frames
    job["status"] = "completed" if job["progress"] == job["range"][1] - job["range"][0] else "running"
    return {"ok":True, **job}


@mcp.tool()
def preview_cancel(preview_id: str) -> dict[str, Any]:
    """Cancel a queued or running cue preview without changing the accepted take revision."""
    job = preview_jobs.get(preview_id)
    if job is None: return _err("preview_not_found", "preview ID is not active in this server")
    if job["status"] not in {"queued", "running"}:
        return {"ok":False, "error":{"code":"preview_terminal", "message":"completed or cancelled preview cannot be cancelled again"}, **job}
    job["status"] = "cancelled"
    return {"ok":True, **job}


@mcp.tool()
def take_export_godot(take_id: str) -> dict[str, Any]:
    """Export 192 Godot cues from an approved local take save to the launch-configured output directory."""
    if OUTPUT_DIR is None: return _err("output_dir_required", "launch the stdio server with --output-dir or DIRECTOR_OUTPUT_DIR before export")
    record = saved.get(take_id)
    if record is None: return _err("take_not_found", "take ID is not in the approved saved set")
    sheet = godot_sheet(record["take"], _effective_permissions(record["permissions"]), save_id=take_id)
    out = OUTPUT_DIR / f"{take_id}.godot-cues.json"
    fd, temp_name = tempfile.mkstemp(prefix=f".{take_id}.", suffix=".tmp", dir=OUTPUT_DIR)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as stream:
            stream.write(json.dumps(sheet, indent=2) + "\n")
        os.replace(temp_name, out)
    except BaseException:
        try:
            os.unlink(temp_name)
        except FileNotFoundError:
            pass
        raise
    return {"ok":True, "filename":out.name, "frames":len(sheet["cues"]), "fps":sheet["fps"], "cuts":sheet["cuts"],
            "permission_at_export":sheet["permission_at_export"]}


@mcp.tool()
def blender_inspect_actor(actor_id: BLENDER_ACTORS, timeout_seconds: int = 90) -> dict[str, Any]:
    """Read-only metadata inspection of one allowlisted cast GLB through the fixed local Blender wrapper."""
    if isinstance(timeout_seconds, bool) or not isinstance(timeout_seconds, int) or not 1 <= timeout_seconds <= 120:
        return {"ok":False, "error":{"code":"invalid_timeout", "message":"timeout_seconds must be an integer from 1 through 120"}}
    if actor_id not in ACTORS:
        return {"ok":False, "error":{"code":"actor_not_allowed", "message":"actor ID is not in the fixed 15-animal catalog"}}
    command = [sys.executable, "-B", str(BLENDER_JOB), str(BLENDER_INSPECTOR), actor_id]
    try:
        proc = subprocess.Popen(command, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, text=True, env=os.environ.copy(), start_new_session=True)
    except OSError as exc:
        return {"ok":False, "error":{"code":"launch_failed", "message":str(exc)}}
    try:
        stdout, stderr = proc.communicate(timeout=timeout_seconds)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGTERM)
            proc.communicate(timeout=3)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            proc.communicate()
        except ProcessLookupError:
            pass
        return {"ok":False, "error":{"code":"inspection_timeout", "message":f"Blender inspection exceeded {timeout_seconds} seconds and its process group was stopped"}}
    for line in reversed(stdout.splitlines()):
        try:
            result = json.loads(line)
            if proc.returncode == 0 and result.get("asset_id") == actor_id:
                return {"ok":True, "inspector":"Blender 4.5.8 via native/tools/blender_job.py", "report":result}
            break
        except (json.JSONDecodeError, AttributeError):
            continue
    message = "allowlisted cast GLB is missing or Blender did not return its inspection record"
    if proc.returncode not in (0, None):
        message += f" (wrapper exit {proc.returncode})"
    return {"ok":False, "error":{"code":"inspection_failed", "message":message},
            "actor_id":actor_id, "diagnostic":stderr[-1200:]}


@mcp.tool()
def blender_render_proof(actor_id: BLENDER_ACTORS, frame: int, azimuth_deg: float, proof_id: str,
                         timeout_seconds: int = 120) -> dict[str, Any]:
    """Render one fixed 512x512 transparent PNG from an approved cast Take frame, with immutable provenance."""
    if OUTPUT_DIR is None:
        return {"ok":False, "error":{"code":"output_dir_required", "message":"launch with --output-dir or DIRECTOR_OUTPUT_DIR before rendering a proof"}}
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,47}", proof_id):
        return {"ok":False, "error":{"code":"invalid_proof_id", "message":"proof ID must be lowercase letters, digits and hyphens"}}
    if isinstance(frame, bool) or not isinstance(frame, int) or not 0 <= frame <= 191:
        return {"ok":False, "error":{"code":"invalid_frame", "message":"Take frame must be an integer in [0,191]"}}
    if isinstance(azimuth_deg, bool) or not isinstance(azimuth_deg, (int,float)) or not math.isfinite(azimuth_deg) or not -180 <= azimuth_deg <= 180:
        return {"ok":False, "error":{"code":"invalid_azimuth", "message":"azimuth_deg must be finite and in [-180,180]"}}
    if isinstance(timeout_seconds, bool) or not isinstance(timeout_seconds, int) or not 1 <= timeout_seconds <= 120:
        return {"ok":False, "error":{"code":"invalid_timeout", "message":"timeout_seconds must be an integer from 1 through 120"}}
    director_root = (ROOT / "native/director").resolve(strict=True)
    if OUTPUT_DIR == director_root or director_root in OUTPUT_DIR.parents:
        return {"ok":False, "error":{"code":"output_dir_forbidden", "message":"proof stills must be outside the native/director source tree"}}
    proof_dir = OUTPUT_DIR / "proofs"
    if proof_dir.is_symlink():
        return {"ok":False, "error":{"code":"invalid_output_dir", "message":"proof output directory may not be a symlink"}}
    if any((proof_dir / (proof_id + suffix)).exists() for suffix in (".png", ".json")):
        return {"ok":False, "error":{"code":"proof_immutable", "message":"proof ID already exists and cannot be replaced"}}
    command = [sys.executable, "-B", str(BLENDER_JOB), str(BLENDER_PROOF_SCRIPT),
               proof_id, actor_id, str(frame), str(float(azimuth_deg))]
    child_env = os.environ.copy()
    child_env["DIRECTOR_OUTPUT_DIR"] = str(OUTPUT_DIR)
    try:
        proc = subprocess.Popen(command, cwd=ROOT, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, text=True, env=child_env, start_new_session=True)
    except OSError:
        return {"ok":False, "error":{"code":"launch_failed", "message":"fixed Blender proof wrapper could not start"}}
    try:
        stdout, _stderr = proc.communicate(timeout=timeout_seconds)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGTERM)
            proc.communicate(timeout=3)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            proc.communicate()
        except ProcessLookupError:
            pass
        return {"ok":False, "error":{"code":"proof_timeout", "message":f"Blender proof exceeded {timeout_seconds} seconds; process group stopped"}}
    result = None
    for line in reversed(stdout.splitlines()):
        try:
            candidate = json.loads(line)
            if isinstance(candidate, dict) and (candidate.get("proof_id") == proof_id or candidate.get("ok") is False):
                result = candidate
                break
        except json.JSONDecodeError:
            continue
    if proc.returncode != 0 or not result or not result.get("ok"):
        return {"ok":False, "error":{"code":"proof_failed", "message":"fixed Blender render did not complete"},
                "proof_id":proof_id}
    if result.get("image") != f"proofs/{proof_id}.png" or result.get("provenance") != f"proofs/{proof_id}.json":
        return {"ok":False, "error":{"code":"invalid_proof_result", "message":"Blender returned unexpected path metadata"}}
    return {"ok":True, "proof_id":proof_id, "actor_id":actor_id, "frame":frame,
            "azimuth_deg":float(azimuth_deg), "resolution":[512,512], "image_relative":result["image"],
            "provenance_relative":result["provenance"], "png_bytes":result["png_bytes"],
            "renderer":result["renderer"], "immutable":True}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Local creative director MCP stdio server")
    parser.add_argument("--output-dir", default=os.environ.get("DIRECTOR_OUTPUT_DIR"),
                        help="existing directory for immutable saves and Godot exports; can use DIRECTOR_OUTPUT_DIR")
    options = parser.parse_args()
    try:
        _configure_output_dir(options.output_dir)
    except ValueError as exc:
        raise SystemExit(str(exc))
    _load_saved()
    mcp.run(transport="stdio")
