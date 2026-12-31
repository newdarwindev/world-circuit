"""Attach read-only scene observations to the pinned game at authoring time.

No edits to the original document, ledger, gameplay, frame clock, inputs or
results. Existing rulesDigest refers to the original simulation. Each new
embedded document and observer has a separate digest in stage.json.
"""
import hashlib
import json
from pathlib import Path
import sys
import os
import re

HERE = Path(__file__).resolve().parent
BASE = HERE.parent / "bridge"
GAME = "7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e"


def digest(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def generate():
    body = (BASE / "World-Circuit.html").read_text(encoding="utf-8")
    if digest(body) != GAME:
        raise ValueError("Unrecognized game source")
    before = body.index("const [catalog,modules]=") + len("const [catalog,modules]=")
    (rows, games), end = json.JSONDecoder().raw_decode(body, before)
    files = {p.stem: p for p in (HERE / "boards").glob("*.js")}
    if set(games) != set(files) or len(rows) != 8:
        raise ValueError("Require one adapter per mode")
    receipt = {"schema":"wc-stage-build/1", "game":GAME, "modes":{}}
    template = (HERE / "register.js").read_text(encoding="utf-8")
    for row in rows:
        key = row["mode_id"]
        original = games[key]
        if row["embedded_sha256"] != digest(original):
            raise ValueError("Inconsistent original " + key)
        hook = files[key].read_text(encoding="utf-8").strip()
        if not re.fullmatch(r"\(emit\)\s*=>\s*\{.*\}",hook,flags=re.S) or "</script" in hook.lower():
            raise ValueError("Reader must be one function " + key)
        extension = "\n;" + template.replace("/* MODE */", json.dumps(key)).replace("/* READER */",hook) + "\n"
        if key=="world-anarchy":
            layout=(HERE/"layout.js").read_text(encoding="utf-8")
            receipt["layout"]=digest(layout)
            extension += "\n;" + layout + "\n"
        cut = original.rfind("</script>")
        if key not in ("windowball","director-cut"):
            cut = original.rfind("})();",0,cut)
        if cut < 1:
            raise ValueError("Missing script boundary for "+key)
        # Insert in the local game's own lexical scope, after simulation startup.
        modified = original[:cut]+extension+original[cut:]
        if modified.replace(extension, "", 1) != original:
            raise ValueError("Unexpected mechanical change")
        games[key] = modified
        receipt["modes"][key] = dict(mechanics=row["rulesDigest"], original=digest(original),
                                      reader=digest(extension), embedded=digest(modified))
        row["embedded_sha256"] = digest(modified)
    encoded = json.dumps([rows,games],ensure_ascii=True,separators=(",",":"),allow_nan=False).replace("<", "\\u003c")
    result = body[:before]+encoded+body[end:]
    receipt["stage"] = digest(result)
    return result.encode("utf-8"), (json.dumps(receipt,indent=2,sort_keys=True)+"\n").encode("utf-8")


if __name__=="__main__":
    os.umask(0o077)
    assets = zip((BASE/"Studio.html",HERE/"stage.json"),generate())
    for path,data in assets:
        if "--check" in sys.argv:
            if not path.exists() or path.read_bytes()!=data:
                raise ValueError("Source mismatch "+str(path.name))
        else:
            path.write_bytes(data)
        print(path.name,len(data),hashlib.sha256(data).hexdigest())
