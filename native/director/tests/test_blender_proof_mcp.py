"""Render one bounded actor-frame proof through the real local MCP stdio server."""
import asyncio
import json
import os
import sys
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path(__file__).resolve().parents[3]
SERVER = ROOT / "native/director/server.py"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def payload(result):
    if result.isError:
        raise RuntimeError("MCP proof call failed")
    if result.structuredContent is not None:
        return result.structuredContent
    return json.loads(result.content[0].text)


async def main():
    raw = os.environ.get("DIRECTOR_PROOF_TEST_OUTPUT_DIR")
    if not raw:
        raise SystemExit("set DIRECTOR_PROOF_TEST_OUTPUT_DIR to an existing explicit output directory")
    output_dir = Path(raw).expanduser()
    if not output_dir.is_absolute():
        output_dir = ROOT / output_dir
    output_dir = output_dir.resolve(strict=True)
    assert output_dir.is_dir()
    proof_id = os.environ.get("DIRECTOR_PROOF_ID", "proof-owl-frame-048-front")
    frame = int(os.environ.get("DIRECTOR_PROOF_FRAME", "48"))
    azimuth = float(os.environ.get("DIRECTOR_PROOF_AZIMUTH", "0"))
    params = StdioServerParameters(command=sys.executable,
        args=["-B",str(SERVER),"--output-dir",str(output_dir)], cwd=str(ROOT), env=os.environ.copy())
    async with stdio_client(params) as (read_stream, write_stream):
        async with ClientSession(read_stream, write_stream) as session:
            await session.initialize()
            tools = await session.list_tools()
            assert "blender_render_proof" in {item.name for item in tools.tools}
            result = payload(await session.call_tool("blender_render_proof", {
                "actor_id":"owl", "frame":frame, "azimuth_deg":azimuth, "proof_id":proof_id, "timeout_seconds":120}))
            assert result["ok"], result
            assert result["resolution"] == [512,512] and result["immutable"]
            assert result["image_relative"] == f"proofs/{proof_id}.png"
            assert result["provenance_relative"] == f"proofs/{proof_id}.json"
            assert str(output_dir) not in json.dumps(result)
            proof_dir = output_dir / "proofs"
            png = proof_dir / f"{proof_id}.png"
            meta_path = proof_dir / f"{proof_id}.json"
            image = png.read_bytes()
            assert image.startswith(PNG_SIGNATURE) and len(image) == result["png_bytes"]
            assert image[25] == 6, "PNG must be 8-bit RGBA with alpha channel"
            provenance = json.loads(meta_path.read_text())
            assert provenance["schema"] == "blender-proof/1"
            assert provenance["asset_sha256"] and provenance["take_frame_index"] == frame
            assert provenance["camera_azimuth_deg"] == azimuth and provenance["resolution"] == [512,512]
            assert provenance["image"] == f"proofs/{proof_id}.png"
            assert provenance["startup_objects_before_import"] == 0
            assert provenance["matches_source_glb"] is True
            assert provenance["source_glb_triangles"] == provenance["triangles"]
            if os.environ.get("DIRECTOR_PROOF_EXPECT_OWL_TRIANGLES") == "80052":
                assert provenance["actor_id"] == "owl" and provenance["triangles"] == 80052
            assert str(output_dir) not in json.dumps(provenance)
            inspection = payload(await session.call_tool("blender_inspect_actor", {"actor_id":"owl","timeout_seconds":120}))
            assert inspection["ok"] and inspection["report"]["asset_id"] == "owl"
            assert inspection["report"]["triangles"] == provenance["triangles"]
            assert inspection["report"]["startup_objects_before_import"] == 0
            assert inspection["report"]["source_glb_triangles"] == inspection["report"]["triangles"]
            if provenance["actor_id"] == "owl":
                assert inspection["report"]["triangles"] == 80052
            duplicate = payload(await session.call_tool("blender_render_proof", {
                "actor_id":"owl", "frame":frame, "azimuth_deg":azimuth, "proof_id":proof_id, "timeout_seconds":120}))
            assert duplicate["error"]["code"] == "proof_immutable"
            report = {"test":"blender-proof-stdio/1", "actor_id":"owl", "frame":frame,
                "azimuth_deg":azimuth, "resolution":[512,512], "renderer":result["renderer"],
                "image_relative":result["image_relative"], "provenance_relative":result["provenance_relative"],
                "png_bytes":result["png_bytes"], "png_rgba_alpha":True, "immutable_duplicate_rejected":True,
                "transfer_paths_sanitized":True, "triangles":provenance["triangles"],
                "source_glb_triangles":provenance["source_glb_triangles"],
                "inspector_triangles":inspection["report"]["triangles"],
                "startup_objects_before_import":provenance["startup_objects_before_import"],
                "ignored_non_source_meshes":provenance["ignored_non_source_meshes"]}
            report_path = os.environ.get("DIRECTOR_PROOF_TEST_REPORT")
            if report_path:
                path = Path(report_path)
                if not path.is_absolute(): path = ROOT / path
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(json.dumps(report, indent=2) + "\n")
            print(json.dumps(report, sort_keys=True))


asyncio.run(main())
