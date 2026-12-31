"""Offline interchange example for an original 8 s Eagle cue sheet."""
import argparse
import asyncio
import json
import os
from pathlib import Path
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path(__file__).resolve().parents[3]


async def write_example(path):
    path.mkdir(parents=True, exist_ok=True)
    output = path / "eagle-desk-r1.godot-cues.json"
    if output.exists():
        raise FileExistsError("Use an empty example directory")
    params = StdioServerParameters(
        command=sys.executable, cwd=str(ROOT),
        args=["-B", str(ROOT/"native/director/server.py"), "--output-dir",str(path)],
        env=dict(os.environ),
    )
    operations = [
        dict(op="actor.motion", actor="eagle", pose="point", start=48, end=120,
             speed=1.0, contact="card", root_path="locked"),
        dict(op="actor.emotion", actor="eagle", frame=38, emotion="focus", intensity=.78,
             eye_target="card", blend_frames=10),
        dict(op="actor.emotion", actor="eagle", frame=122, emotion="delight", intensity=.85,
             eye_target="eyes", blend_frames=9),
        dict(op="camera.frame",camera="A",mm=45,aim="eyes",
             position=[-.42,-2.75,1.43],target=[-.33,-.20,1.20]),
        dict(op="camera.frame",camera="B",mm=62,aim="card"),
        dict(op="camera.path",camera="B",path="desk-slide-v1",ease="ease-in",
             focus_m=[1.19,.94],roll=-2.8,f_stop=5.6),
        dict(op="view.compose",source="mock-card",rect=[.64,.05,.31,.31],opacity=.50,layer=1),
        dict(op="edit.cut",camera="B",frame=68),
        dict(op="edit.cut",camera="A",frame=114),
    ]

    async with stdio_client(params) as pair:
        async with ClientSession(*pair) as session:
            await session.initialize()

            async def tool(name, **kwargs):
                result = await session.call_tool(name, kwargs)
                payload = result.structuredContent or json.loads(result.content[0].text)
                assert not result.isError and payload.get("ok"), payload
                return payload

            await tool("scene_transaction", operations_json=json.dumps(operations),
                       expected_revision=1, commit=True)
            await tool("take_save", take_id="eagle-desk-r1")
            report = await tool("take_export_godot", take_id="eagle-desk-r1")
            assert not report["permission_at_export"]

    sheet = json.loads(output.read_text())
    assert sheet["cameras"]["A"]["position"] == [-.42,1.43,2.75]
    assert sheet["cues"][88]["camera"]=="B" and sheet["cues"][119]["camera"]=="A"
    assert all(not row["inset"] and row["actor"]=="eagle" for row in sheet["cues"])
    print(json.dumps({"filename":output.name,"cues":len(sheet["cues"]),
                      "cuts":sheet["cuts"],"output":False,"space":sheet["camera_space"]}))


if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument("new_directory",type=Path)
    asyncio.run(write_example(parser.parse_args().new_directory.resolve()))
