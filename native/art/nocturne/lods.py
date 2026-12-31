"""Apply the normal rig and geometry checks without touching the room rig."""
import importlib.util
import sys
from pathlib import Path

NATIVE = Path(__file__).resolve().parents[2]
VARIANT = NATIVE / "project/assets/variants"
spec = importlib.util.spec_from_file_location("reducer", NATIVE / "tools/lod/build.py")
reducer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reducer)
reducer.CAST = VARIANT / "cast"
reducer.OUTS = {level:VARIANT / ("lod%d" % level) for level in (1, 2)}
reducer.REPORT = Path(__file__).resolve().parent / "levels.json"
sys.argv = ["lods.py", "--", "owl"]
reducer.main()
