"""Reproducible standalone HTML composition. No package manager or external assets."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BASE = "reference/rc1/World-Circuit.html"
RC1 = "bd9d88f80e7887140dfd1120360af22e6064547528fc0c64e5db0b445b5a51ec"
REVISIONS = dict(zip("ABCDEF", ["RC2","RC3","RC4","RC5","RC6","RC7"]))
SOURCES = {}


def digest(b):
    return hashlib.sha256(b if isinstance(b, bytes) else b.encode()).hexdigest()


def read(name):
    source = (ROOT / name).read_bytes()
    SOURCES[name] = digest(source)
    return source.decode("utf-8")


def splice(text, marker, value):
    if text.count(marker) != 1:
        raise ValueError(f"Expected one {marker!r}, got {text.count(marker)}")
    return text.replace(marker, value, 1)


def as_js(obj):
    return json.dumps(obj, ensure_ascii=True, separators=(",", ":"), allow_nan=False).replace("<", "\\u003c")


def output(path, string):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as file:
        file.write(string.encode("utf-8"))
        name = file.name
    os.replace(name, path)


def baseline():
    text = read(BASE)
    if digest(text) != RC1:
        raise ValueError("RC1 has changed")
    marker = "const [catalog,modules]="
    offset = text.index(marker) + len(marker)
    (rows, games), _ = json.JSONDecoder().raw_decode(text, offset)
    assert len(rows) == len(games) == 8
    pins = json.loads(read("reference/seed.json"))
    for row in rows:
        game = row["mode_id"]
        assert digest(games[game]) == row["embedded_sha256"]
        if game != "camera-tag":
            start = games[game].index("<script>") + len("<script>")
            end = games[game].index("</script>", start)
            assert "/*WC_VISIT*/null" in games[game][start:end]
            games[game] = games[game][:start] + "/* WC_BRIDGE */" + games[game][end:]
        assert digest(games[game]) == pins[f"src/games/{game}/index.html"]
    return rows, games


def game_source(game, text):
    """Bind simulation sites. Leave the browser clock and other worlds untouched."""
    text = splice(text, "<html", '<html data-wc-game="' + game + '"')
    text = splice(text, "</style>", "</style>/* WC_STYLES */")
    if game == "portal-arcade":
        text = splice(text, "function draft(text,moveFocus=true){", "function draft(text,moveFocus=true,recipe=null){")
        text = splice(text, "let next=parse(text);", "let next=recipe||parse(text);")
        text = splice(text, "draft($('prompt').value);", "recordDraft();")
        text = splice(text, "window.addEventListener('message',e=>{", "function restorePortal(e){")
        hook = """}
window.addEventListener('message',e=>{
  if(!WCGame.replay&&e.source===parent&&e.data?.type==='ndwc:resume')returnGuest(e.data.reward);
});
"""
        text = splice(text, "});\nfunction hub(id){", hook + read("src/core/runtime/portal.js") + "\nfunction hub(id){")
    if game == "camera-tag":
        assert text.count("/*C1_LAUNCH*/null") == 1
        text = splice(text, "<script>", "/* WC_ENGINE */\n<script>")
    else:
        text = splice(text, "<script>/* WC_BRIDGE */</script>", "/* WC_ENGINE */\n/* WC_WIRE */")
    text = re.sub(r'(?<![\w.])requestAnimationFrame\(', 'WCGame.raf(', text)
    text = text.replace("performance.now()", "WCGame.now()")
    text = text.replace("window.crypto.getRandomValues(word)", "WCGame.fill(word)")
    text = text.replace("Math.random()", "WCGame.random()")
    text = re.sub(r'(?<![\w.])(?:window\.)?parent\.postMessage\(', 'WCGame.send(', text)
    text = re.sub(r'(\b[\w$]+(?:\.\w+)*)\.setPointerCapture\(([\w.]+)\)', r'WCGame.capture(\1,\2)', text)
    text = text.replace('el.hasPointerCapture(e.pointerId)', 'WCGame.hasCapture(el,e.pointerId)')
    # In replay the game is noninteractive. Leave focus on the host playback controls.
    for el in ["world","court","field","cv","node","target","$('retry')","$('start')","$('primary')",
               "$('go')","$('name')","$('prompt')","$('actions').firstElementChild",
               "$('options').firstChild","(d.querySelector('.primary')||d.querySelector('button'))"]:
        text = text.replace(el+".focus?.(", "WCGame.focus("+el+",")
        text = text.replace(el+".focus(", "WCGame.focus("+el+",")
    text = text.replace("button?.focus(", "WCGame.focus(button,")
    text = text.replace("document.addEventListener('visibilitychange',","WCGame.onVisibility(")
    text = text.replace("window.addEventListener('blur',","WCGame.onBlur(")
    text = text.replace("addEventListener('blur',","WCGame.onBlur(")
    if re.search(r"(?<!WCGame)\.focus(?:\?\.)?\(", text):
        raise ValueError("Unscoped game focus in "+game)
    if not re.search(r"WCGame\??\.observe(?:\?\.)?\(", text):
        end = text.rfind("</script>")
        if game not in ("windowball","director-cut"):
            end = text.rfind("})();", 0, end)
        if end < 1:
            raise ValueError("Missing closure for "+game)
        expr = json.loads(read("src/core/runtime/observers.json"))[game]
        text = text[:end]+"\n;WCGame.observe(()=>("+expr+"));\n"+text[end:]
    return text


def assemble(stage, selected):
    SOURCES.clear()
    options = json.loads(read("src/config.json"))
    base_catalog, seeds = baseline()
    catalog = json.loads(read("src/hub/catalog.json"))
    ids = [r["mode_id"] for r in catalog]
    if ids != list(seeds) or [(r["title"], r["subgames"]) for r in catalog] != [
            (r["title"], r["subgames"]) for r in base_catalog]:
        raise ValueError("Unreviewed registry change")
    if selected is None:
        selected = {"camera-tag"} if stage == "A" else set(ids)
    if selected - set(ids):
        raise ValueError("Unknown mode")
    revision = REVISIONS[stage]
    head = read("src/hub/index.html")

    def parts(paths):
        return "\n".join(read("src/" + path) for path in paths)

    runtime = parts(options["child"] + (options["depth"] if stage >= "B" else []))
    wire = read("src/core/runtime/bridge.js")
    layout = parts(options["child_styles"])
    common = {"runtime": runtime, "wire": wire, "layout": layout}
    studio = parts(options["studio"]) if stage >= "C" else ""
    if studio:
        assert "</script" not in studio.lower()
        common["display"] = parts(options["presentation"])
        head = splice(head, "<script>", '<script id="wc-renderer">'+studio+'</script>\n<script>')
    games = {}
    for row in catalog:
        game = row["mode_id"]
        code = read("src/games/" + game + "/index.html") if game in selected else seeds[game]
        adapted = game_source(game, code)
        if stage >= "D" and game == "world-anarchy":
            quarry = read("src/games/world-anarchy/quarry.js")
            # The second course can be entered from the ready screen only.
            adapted = splice(adapted, "/* WC_WIRE */", "/* WC_WIRE */\n<script>" + quarry + "</script>")
            adapted = splice(adapted, "$('guide').hidden=over;", """$('guide').hidden=over;
 if($('quarry-open'))$('quarry-open').hidden=s.mode!=='ready';""")
            adapted = splice(adapted, "votes:s.votes}", "votes:s.votes,quarry:window.WCQuarry?.observe()}")
        if stage >= "D" and game == "windowball":
            trail = read("src/games/windowball/trail.js")
            adapted = splice(adapted, "/* WC_WIRE */", "/* WC_WIRE */\n<script>" + trail + "</script>")
            adapted = splice(adapted, "function paintCircuit(){", """const starTrail=WCTrail.create();
starTrail.enabled=WCConfig.trail===true;
function trailAt(x,y){
  if(phase==='play')WCTrail.draw(c,x,y,minimal,starTrail);
}
function paintCircuit(){""")
            adapted = splice(adapted, "if(b.goalArmed){c.strokeStyle=gold;", "trailAt(b.x,b.y);\n  if(b.goalArmed){c.strokeStyle=gold;")
            adapted = splice(adapted, "if(!minimal&&phase==='play'&&!wait){", "if(!minimal&&!starTrail.enabled&&phase==='play'&&!wait){")
            adapted = splice(adapted, "  ball(x,b.y,phase===", "  trailAt(x,b.y);\n  ball(x,b.y,phase===")
            adapted = splice(adapted, "function reset(){", "function reset(){\n  WCTrail.reset(starTrail);")
            adapted = splice(adapted, "function motion(){", "function motion(){ WCTrail.reset(starTrail);")
        games[game] = adapted
        row["base_sha256"] = row["embedded_sha256"]
        row["source_sha256"] = digest(code)
        row["embedded_sha256"] = digest(adapted)
        row["rulesDigest"] = digest(as_js([game, adapted, runtime, wire]))
        row["lifecycle"] = "wc-runtime-v1"
        row["modeVersion"] = "v1"
        for key in list(row):
            if "library_id" in key:
                del row[key]
    head = splice(head, "/* WC_CATALOG */", as_js([catalog, games]))
    for name, path in (("ledger.js", "core/persistence/ledger.js"),
                       ("progress.js", "hub/progress.js"), ("host.js", "hub/host.js"),
                       ("attempts.js", "hub/attempts.js")):
        head = splice(head, "/* WC_FILE " + name + " */", "\n"+read("src/"+path)+"\n")
    head = splice(head, "/* WC_SHARED */", "const WCPackage=" + as_js(common) +
                  ";\nconst WCRevision=" + as_js(revision) + ";\n" + parts(options["before"]))
    head = splice(head, "/* WC_HUB */", parts(options["after"] + (options["art"] if stage >= "B" else []) + (options["cast"] if studio else []) + (options["campaign"] if stage >= "D" else [])))
    head = splice(head, "/* WC_HUB_STYLE */", parts(options["styles"] + (options["art_styles"] if stage >= "B" else []) + (options["cast_styles"] if studio else []) + (options["campaign_styles"] if stage >= "D" else [])))
    head = splice(head, "/* WC_STUDIO */", "")
    head = head.replace("{{WC_REV}}", revision)
    assert re.search(r'<iframe[^>]*sandbox="allow-scripts"', head)
    if re.search(r'<(?:script|link|img|iframe)\b[^>]*(?:src|href)=["\'](?:https?:|//)', head, re.I):
        raise ValueError("Remote asset in assembled product")
    manifest = dict(product="World Circuit", revision=revision, stage=stage, reference=RC1,
                    sha256=digest(head), bytes=len(head.encode()), version=1, live_modes=sorted(selected),
                    games=[{k: row[k] for k in ("mode_id","title","subgames","modeVersion","lifecycle",
                           "base_sha256","source_sha256","embedded_sha256","rulesDigest")} for row in catalog],
                    shared={k:digest(v) for k,v in common.items()}, sources=dict(sorted(SOURCES.items())))
    return head, manifest, games, common, studio


def main():
    os.umask(0o077)
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--stage", choices=REVISIONS, default="A")
    cli.add_argument("--modes", help="Comma-separated development lanes. Other lanes remain at RC1.")
    cli.add_argument("--out", type=Path)
    cli.add_argument("--standalone", action="store_true")
    cli.add_argument("--freeze", action="store_true", help="Save verified build inputs beside a new candidate.")
    args = cli.parse_args()
    dest = args.out or ROOT / "dist" / args.stage
    if dest.resolve().is_relative_to((ROOT / "reference").resolve()):
        raise ValueError("Reference tree is immutable")
    if args.freeze and dest.exists():
        raise FileExistsError("Choose a new directory to freeze a candidate")
    modes = set(filter(None,args.modes.split(","))) if args.modes is not None else None
    head, report, games, common, studio = assemble(args.stage, modes)
    report["sources"]["tools/build.py"] = digest(Path(__file__).read_bytes())
    if args.standalone:
        report["standalone"] = {}
        for name, source in games.items():
            cfg = {"modeId":name, "game":"G0"+str(list(games).index(name)+1), "seed":106, "serial":1, "route":"standalone", "frame":1, "standalone":True,
                   "modeVersion":"v1", "reduced":False, "venue":"canopy", "challenge":False, "speed":1}
            renderer = "<script>"+studio+"</script>" if studio else ""
            engine = renderer+"<script>const WCConfig="+as_js(cfg)+";\n"+common["runtime"]+"\n"+common.get("display","")+"</script>"
            page = source.replace("/* WC_STYLES */","<style>"+common["layout"]+"</style>")
            page = page.replace("/* WC_ENGINE */",engine).replace("/* WC_WIRE */","")
            page = page.replace("/*C1_LAUNCH*/null","null")
            output(dest / "Games" / (name+".html"), page)
            report["standalone"][name]=digest(page)
    output(dest/"World-Circuit.html",head)
    output(dest/"build.json",json.dumps(report,indent=2,ensure_ascii=False,sort_keys=True)+"\n")
    if args.freeze:
        for name, expected in report["sources"].items():
            data = (ROOT / name).read_bytes()
            if digest(data) != expected:
                raise ValueError("Changed during build " + name)
            output(dest / "source" / name, data.decode("utf-8"))
        _, originals = baseline()
        for name, original in originals.items():
            if name not in report["live_modes"]:
                output(dest / "source/src/games" / name / "index.html", original)
    print(report["revision"],report["sha256"],report["bytes"],"bytes,",len(games),"games")


if __name__ == "__main__":
    main()
