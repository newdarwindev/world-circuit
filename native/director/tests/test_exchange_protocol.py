"""Offline two-client compatibility and local take-exchange acceptance test."""
import asyncio
import hashlib
from importlib.metadata import version
import json
import os
import tempfile
from pathlib import Path
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path(__file__).resolve().parents[3]
SERVER = ROOT / "native/director/server.py"
TEST_ROOT = Path(__file__).resolve().parent
FIXTURE_FILES = [ROOT / "native/director/fixtures/owl.json", ROOT / "native/director/fixtures/owl.godot-cues.json"]


def payload(result):
    if result.isError:
        return {"mcp_error": result.content[0].text if result.content else "MCP error"}
    if result.structuredContent is not None:
        return result.structuredContent
    return json.loads(result.content[0].text)


async def run_client(client_name: str, output_dir: Path) -> dict:
    env = os.environ.copy()
    args = ["-B", str(SERVER)]
    if client_name == "A":
        args.extend(["--output-dir", str(output_dir)])
    else:
        env["DIRECTOR_OUTPUT_DIR"] = str(output_dir)
    params = StdioServerParameters(command=sys.executable, args=args, cwd=str(ROOT), env=env)
    record = {"client":client_name, "calls":[], "tool_names":[], "schemas":{}}

    def keep(name, value):
        record["calls"].append({"name":name, "result":value})
        return value

    async with stdio_client(params) as (read_stream, write_stream):
        async with ClientSession(read_stream, write_stream) as session:
            await session.initialize()
            listing = await session.list_tools()
            record["tool_names"] = sorted(item.name for item in listing.tools)
            record["schemas"] = {item.name:item.inputSchema for item in listing.tools}
            describe = keep("scene_describe.initial", payload(await session.call_tool("scene_describe", {})))
            assert describe["media"] == [{"id":"mock-card", "kind":"synthetic", "preview":False, "output":False}]

            operations = [
                {"op":"actor.motion", "actor":"owl", "start":48, "end":120, "pose":"point", "speed":1.0, "root_path":"locked", "contact":"card"},
                {"op":"actor.emotion", "actor":"owl", "frame":48, "emotion":"focus", "intensity":0.75, "eye_target":"card", "blend_frames":8},
                {"op":"camera.frame", "camera":"A", "mm":42, "aim":"eyes", "position":[0.0,-2.58,1.39], "target":[0.0,-0.15,1.12], "aspect":1.7778, "safe_margin":0.05},
                {"op":"camera.path", "camera":"B", "path":"desk-slide-v1", "ease":"smooth", "focus_m":[1.1,0.85], "f_stop":4.0},
                {"op":"edit.cut", "frame":72, "camera":"B"},
                {"op":"view.compose", "source":"mock-card", "rect":[0.65,0.06,0.3,0.3], "opacity":0.75, "layer":1, "fit":"contain"},
            ]
            dry = keep("transaction.valid.dry", payload(await session.call_tool("scene_transaction", {
                "operations_json":json.dumps(operations), "expected_revision":1, "commit":False})))
            assert dry["ok"] and not dry["committed"] and dry["revision"] == 1
            committed = keep("transaction.valid.commit", payload(await session.call_tool("scene_transaction", {
                "operations_json":json.dumps(operations), "expected_revision":1, "commit":True})))
            assert committed["ok"] and committed["committed"] and committed["revision"] == 2
            accepted_state = keep("scene.describe.accepted_state", payload(await session.call_tool("scene_describe", {})))

            invalid_batches = [
                ("bad_actor", [{"op":"actor.motion", "actor":"Owl", "start":0, "end":192, "pose":"idle"}]),
                ("bad_pose", [{"op":"actor.motion", "actor":"owl", "start":0, "end":192, "pose":"wave"}]),
                ("bad_emotion", [{"op":"actor.emotion", "actor":"owl", "frame":10, "emotion":"angry", "intensity":0.5}]),
                ("bad_intensity", [{"op":"actor.emotion", "actor":"owl", "frame":10, "emotion":"focus", "intensity":1.01}]),
                ("bad_lens", [{"op":"camera.frame", "camera":"A", "mm":121, "aim":"eyes"}]),
                ("bad_path", [{"op":"camera.path", "camera":"A", "path":"filesystem"}]),
                ("bad_cut", [{"op":"edit.cut", "frame":72, "camera":"C"}]),
                ("bad_view_source", [{"op":"view.compose", "source":"desktop", "rect":[0,0,1,1], "opacity":1, "layer":0}]),
                ("bad_view_bounds", [{"op":"view.compose", "source":"mock-card", "rect":[0.8,0.8,0.3,0.3], "opacity":1, "layer":0}]),
                ("unknown_operation", [{"op":"general.script", "source":"print(1)"}]),
            ]
            for label, batch in invalid_batches:
                result = keep("transaction.invalid." + label, payload(await session.call_tool("scene_transaction", {
                    "operations_json":json.dumps(batch), "expected_revision":2, "commit":True})))
                assert not result["ok"] and result["revision"] == 2 and not result["committed"], (label,result)
            malformed = keep("transaction.invalid.malformed_json", payload(await session.call_tool("scene_transaction", {
                "operations_json":"{", "expected_revision":2, "commit":True})))
            assert malformed["error"]["code"] == "invalid_json"
            empty = keep("transaction.invalid.empty", payload(await session.call_tool("scene_transaction", {
                "operations_json":"[]", "expected_revision":2, "commit":True})))
            assert empty["error"]["code"] == "invalid_operations"
            stale = keep("transaction.invalid.stale_revision", payload(await session.call_tool("scene_transaction", {
                "operations_json":json.dumps(operations[:1]), "expected_revision":1, "commit":True})))
            assert stale["error"]["code"] == "stale_revision" and stale["revision"] == 2
            atomic = keep("transaction.invalid.atomic_rollback", payload(await session.call_tool("scene_transaction", {
                "operations_json":json.dumps([{"op":"camera.frame", "camera":"A", "mm":55, "aim":"eyes"},
                                                {"op":"actor.motion", "actor":"OWL", "start":0, "end":192, "pose":"idle"}]),
                "expected_revision":2, "commit":True})))
            assert not atomic["ok"] and atomic["revision"] == 2 and not atomic["committed"]
            after_invalid = keep("scene.describe.after_rejections", payload(await session.call_tool("scene_describe", {})))
            assert after_invalid["revision"] == accepted_state["revision"] == 2
            assert after_invalid["draft_sha256"] == accepted_state["draft_sha256"]
            unknown_media = keep("permission.invalid.source", payload(await session.call_tool("source_permission", {
                "source_id":"http-video","scope":"preview","action":"grant"})))
            assert unknown_media["error"]["code"] == "source_not_allowed"
            bad_scope = keep("permission.invalid.scope", payload(await session.call_tool("source_permission", {
                "source_id":"mock-card","scope":"desktop","action":"grant"})))
            assert bad_scope["error"]["code"] == "invalid_permission"
            proof_bad_frame = keep("proof.invalid.frame", payload(await session.call_tool("blender_render_proof", {
                "actor_id":"owl","frame":192,"azimuth_deg":0,"proof_id":"bad-frame"})))
            assert proof_bad_frame["error"]["code"] == "invalid_frame"
            proof_bad_azimuth = keep("proof.invalid.azimuth", payload(await session.call_tool("blender_render_proof", {
                "actor_id":"owl","frame":48,"azimuth_deg":181,"proof_id":"bad-azimuth"})))
            assert proof_bad_azimuth["error"]["code"] == "invalid_azimuth"
            proof_bad_id = keep("proof.invalid.id", payload(await session.call_tool("blender_render_proof", {
                "actor_id":"owl","frame":48,"azimuth_deg":0,"proof_id":"Bad ID"})))
            assert proof_bad_id["error"]["code"] == "invalid_proof_id"
            proof_source_tree = keep("proof.invalid.source_tree_output", payload(await session.call_tool("blender_render_proof", {
                "actor_id":"owl","frame":48,"azimuth_deg":0,"proof_id":"source-tree-output"})))
            assert proof_source_tree["error"]["code"] == "output_dir_forbidden"

            # Cancellation before start, in progress, and with one frame remaining.
            before_job = keep("preview.cancel.before_start.create", payload(await session.call_tool("preview_start", {"start":0,"end":100})))
            before = keep("preview.cancel.before_start", payload(await session.call_tool("preview_cancel", {"preview_id":before_job["preview_id"]})))
            assert before["status"] == "cancelled" and before["progress"] == 0
            mid_job = keep("preview.cancel.mid.create", payload(await session.call_tool("preview_start", {"start":0,"end":100})))
            keep("preview.cancel.mid.advance", payload(await session.call_tool("preview_advance", {"preview_id":mid_job["preview_id"],"frames":50})))
            mid = keep("preview.cancel.mid", payload(await session.call_tool("preview_cancel", {"preview_id":mid_job["preview_id"]})))
            assert mid["status"] == "cancelled" and mid["progress"] == 50
            near_job = keep("preview.cancel.near.create", payload(await session.call_tool("preview_start", {"start":0,"end":192})))
            keep("preview.cancel.near.advance", payload(await session.call_tool("preview_advance", {"preview_id":near_job["preview_id"],"frames":191})))
            near = keep("preview.cancel.near", payload(await session.call_tool("preview_cancel", {"preview_id":near_job["preview_id"]})))
            assert near["status"] == "cancelled" and near["progress"] == 191
            bad_cancel = keep("preview.invalid.unknown_cancel", payload(await session.call_tool("preview_cancel", {"preview_id":"missing"})))
            assert bad_cancel["error"]["code"] == "preview_not_found"
            bad_advance = keep("preview.invalid.overrun", payload(await session.call_tool("preview_advance", {"preview_id":near_job["preview_id"],"frames":2})))
            assert bad_advance["error"]["code"] == "preview_terminal"
            post_cancel = keep("preview.accepted_take_preserved", payload(await session.call_tool("scene_describe", {})))
            assert post_cancel["revision"] == 2 and post_cancel["draft_sha256"] == accepted_state["draft_sha256"]
            sample = keep("preview.accepted_cue_preserved", payload(await session.call_tool("preview_range", {"start":88,"end":89})))
            assert sample["cues"][0]["pose"] == "point" and sample["cues"][0]["camera"] == "B"

            # No implicit grant is captured by a save; each scope is independent.
            no_grant_save = keep("take.save.no_grant", payload(await session.call_tool("take_save", {"take_id":"no-grant"})))
            assert no_grant_save["ok"]
            saved_file = json.loads((output_dir / no_grant_save["filename"]).read_text())
            assert saved_file["permissions"]["mock-card"] == {"kind":"synthetic", "preview":False, "output":False}
            no_grant_replay = keep("take.replay.no_grant", payload(await session.call_tool("take_replay", {"take_id":"no-grant","frame":88})))
            assert not no_grant_replay["cue"]["inset"] and no_grant_replay["cue"]["preview_granted"] is False
            sought = keep("take.seek.valid", payload(await session.call_tool("take_seek", {"frame":120})))
            assert sought["frame"] == 120 and sought["cue"]["pose"] == "settle"
            bad_seek = keep("take.seek.invalid_frame", payload(await session.call_tool("take_seek", {"frame":192})))
            assert bad_seek["error"]["code"] == "invalid_frame"
            missing_replay = keep("take.replay.unknown", payload(await session.call_tool("take_replay", {"take_id":"not-saved","frame":0})))
            assert missing_replay["error"]["code"] == "take_not_found"
            invalid_save_id = keep("take.save.invalid_id", payload(await session.call_tool("take_save", {"take_id":"Not valid/"})))
            assert invalid_save_id["error"]["code"] == "invalid_take_id"
            no_grant_export = keep("take.export.no_grant", payload(await session.call_tool("take_export_godot", {"take_id":"no-grant"})))
            assert no_grant_export["ok"] and no_grant_export["permission_at_export"] is False
            exported_file = json.loads((output_dir / no_grant_export["filename"]).read_text())
            assert exported_file["take_id"] == "no-grant" and exported_file["source_take_id"] == "owl-review-r01"
            assert len(exported_file["cues"]) == 192 and exported_file["cuts"] == [[0,"A"],[72,"B"],[120,"A"]]
            assert {"frame","camera","pose","emotion","intensity","inset","actor","clip_time"} <= set(exported_file["cues"][88])
            assert exported_file["cues"][88]["inset"] is False
            duplicate_save = keep("take.invalid.duplicate_id", payload(await session.call_tool("take_save", {"take_id":"no-grant"})))
            assert duplicate_save["error"]["code"] == "immutable_take"
            unsaved_export = keep("take.invalid.unsaved_export", payload(await session.call_tool("take_export_godot", {"take_id":"not-saved"})))
            assert unsaved_export["error"]["code"] == "take_not_found"

            preview_grant = keep("permission.grant.preview", payload(await session.call_tool("source_permission", {
                "source_id":"mock-card","scope":"preview","action":"grant"})))
            assert preview_grant["granted"]
            preview_save = keep("take.save.preview_only", payload(await session.call_tool("take_save", {"take_id":"preview-only"})))
            preview_replay = keep("take.replay.preview_only", payload(await session.call_tool("take_replay", {"take_id":"preview-only","frame":88})))
            assert preview_replay["cue"]["inset"] is True and preview_replay["cue"]["output_granted"] is False
            preview_export = keep("take.export.preview_only", payload(await session.call_tool("take_export_godot", {"take_id":"preview-only"})))
            assert preview_export["permission_at_export"] is False
            output_grant = keep("permission.grant.output", payload(await session.call_tool("source_permission", {
                "source_id":"mock-card","scope":"output","action":"grant"})))
            assert output_grant["granted"]
            saved_grant_export = keep("take.export.no_new_implicit_grant", payload(await session.call_tool("take_export_godot", {"take_id":"preview-only"})))
            assert saved_grant_export["permission_at_export"] is False
            both_save = keep("take.save.both_scopes", payload(await session.call_tool("take_save", {"take_id":"both-scopes"})))
            both_export = keep("take.export.both_scopes", payload(await session.call_tool("take_export_godot", {"take_id":"both-scopes"})))
            assert both_export["permission_at_export"] is True
            both_sheet = json.loads((output_dir / both_export["filename"]).read_text())
            assert both_sheet["cues"][88]["inset"] is True
            revoke_preview = keep("permission.revoke.preview", payload(await session.call_tool("source_permission", {
                "source_id":"mock-card","scope":"preview","action":"revoke"})))
            gated_replay = keep("take.replay.revoked_preview", payload(await session.call_tool("take_replay", {"take_id":"both-scopes","frame":88})))
            assert not gated_replay["cue"]["inset"] and gated_replay["cue"]["output_granted"] is True
            output_still_granted = keep("take.export.preview_revoked_output_allowed", payload(await session.call_tool("take_export_godot", {"take_id":"both-scopes"})))
            assert output_still_granted["permission_at_export"] is True
            revoke_output = keep("permission.revoke.output", payload(await session.call_tool("source_permission", {
                "source_id":"mock-card","scope":"output","action":"revoke"})))
            output_gated = keep("take.export.revoked_output", payload(await session.call_tool("take_export_godot", {"take_id":"both-scopes"})))
            assert output_gated["permission_at_export"] is False

            record["summary"] = {"revision_after_cancel":post_cancel["revision"],
                "preview_cancel_statuses":[before["status"],mid["status"],near["status"]],
                "permission_cases":{"initial_no_grant":not no_grant_replay["cue"]["inset"],
                    "preview_only_not_output":not preview_export["permission_at_export"],
                    "grant_after_save_not_implicit":not saved_grant_export["permission_at_export"],
                    "preview_revoke_preserves_output":output_still_granted["permission_at_export"],
                    "output_revoke_gates_export":not output_gated["permission_at_export"]},
                "saved_ids":["no-grant","preview-only","both-scopes"]}
    return record


async def no_output_configuration_check() -> dict:
    env = os.environ.copy()
    env.pop("DIRECTOR_OUTPUT_DIR", None)
    params = StdioServerParameters(command=sys.executable, args=["-B",str(SERVER)], cwd=str(ROOT), env=env)
    async with stdio_client(params) as (read_stream, write_stream):
        async with ClientSession(read_stream, write_stream) as session:
            await session.initialize()
            save = payload(await session.call_tool("take_save", {"take_id":"must-not-write"}))
            export = payload(await session.call_tool("take_export_godot", {"take_id":"must-not-write"}))
            proof = payload(await session.call_tool("blender_render_proof", {
                "actor_id":"owl","frame":48,"azimuth_deg":0,"proof_id":"not-configured"}))
            assert save["error"]["code"] == "output_dir_required"
            assert export["error"]["code"] == "output_dir_required"
            assert proof["error"]["code"] == "output_dir_required"
            return {"save":save["error"]["code"],"export":export["error"]["code"],"proof":proof["error"]["code"]}


async def main():
    fixture_before = {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in FIXTURE_FILES}
    with tempfile.TemporaryDirectory(prefix="director-exchange-", dir=TEST_ROOT) as temp:
        base = Path(temp)
        a_dir = base / "client-a"
        b_dir = base / "client-b"
        a_dir.mkdir()
        b_dir.mkdir()
        a, b = await asyncio.gather(run_client("A",a_dir), run_client("B",b_dir))
        assert a["tool_names"] == b["tool_names"]
        assert a["schemas"] == b["schemas"]
        assert a["calls"] == b["calls"], "independent clients returned non-equivalent edits or error classes"
        no_output = await no_output_configuration_check()
        fixture_after = {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in FIXTURE_FILES}
        assert fixture_before == fixture_after, "live exchange modified a checked-in fixture"
        report = {"suite":"director-exchange/1", "sdk":"mcp==" + version("mcp"), "clients":["A","B"],
            "protocol_tool_count":len(a["tool_names"]), "compared_tool_names":True,
            "tools":a["tool_names"],
            "compared_tool_schemas":True, "compared_request_result_pairs":len(a["calls"]),
            "all_client_results_equivalent":True, "no_output_directory":no_output,
            "preview_cancel":["queued-before-start","mid-range","one-frame-near-end"],
            "atomicity":["valid dry-run","accepted commit","rejected batch rollback","stale revision"],
            "permission_exchange":["no implicit grant","preview-only","output-only gate","revocation"],
            "take_exchange":["immutable local save","replay","Godot cue export from saved take"],
            "proof_request_validation":["actor allowlist","frame range","bounded azimuth","proof ID","explicit output root","source tree exclusion"],
            "output_configuration":["--output-dir","DIRECTOR_OUTPUT_DIR"],
            "fixture_unchanged":fixture_before == fixture_after, "fixture_sha256":fixture_after}
        dest = os.environ.get("DIRECTOR_TEST_REPORT")
        if dest:
            path = Path(dest)
            if not path.is_absolute(): path = ROOT / path
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(report, sort_keys=True))


asyncio.run(main())
