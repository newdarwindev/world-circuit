"""Live stdio MCP checks against two installed cast exports from workspace root."""
import asyncio
import json
import sys
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path(__file__).resolve().parents[3]
SERVER = ROOT / "native/director/server.py"


def data(result):
    if result.isError:
        raise RuntimeError("MCP tool call failed")
    if result.structuredContent is not None:
        return result.structuredContent
    return json.loads(result.content[0].text)


async def inspect_one(actor_id: str) -> dict:
    parameters = StdioServerParameters(command=sys.executable, args=["-B", str(SERVER)], cwd=str(ROOT))
    async with stdio_client(parameters) as (read_stream, write_stream):
        async with ClientSession(read_stream, write_stream) as session:
            await session.initialize()
            tools = await session.list_tools()
            tool = next((item for item in tools.tools if item.name == "blender_inspect_actor"), None)
            assert tool is not None, "blender_inspect_actor was not registered"
            schema = tool.inputSchema["properties"]["actor_id"]
            assert schema["enum"] == ["ganesha", "owl", "lion", "bear", "cat", "frog", "panda", "otter", "eagle", "tiger", "bat", "wolf", "fox", "leopard", "beetle"]
            result = data(await session.call_tool("blender_inspect_actor", {"actor_id":actor_id,"timeout_seconds":120}))
            assert result["ok"], result
            report = result["report"]
            assert report["asset_id"] == actor_id and report["path_class"] == "cast-catalog"
            assert report["read_only"] and report["mesh_objects"] > 0
            assert report["vertices"] > 0 and report["triangles"] > 0
            assert report["bounds_m"]["min"] is not None and report["bounds_m"]["max"] is not None
            assert isinstance(report["animation_actions"], list)
            assert isinstance(report["materials"], list)
            return report


async def main():
    results = {actor: await inspect_one(actor) for actor in ("owl", "cat")}
    print(json.dumps({"workspace_root":str(ROOT), "actors":results}, sort_keys=True))


asyncio.run(main())
