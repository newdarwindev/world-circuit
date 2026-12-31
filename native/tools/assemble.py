"""Compile an offline World Circuit desktop kit from an isolated source tree.

No fetch, package manager or host setup. Assets in source are release inputs.
The actor and room exporters are different tools for making new assets.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import stat
import zipfile

ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / "native"
TOOLCHAINS = {
    "macos.universal": "a91a7c3bb2faefafef41624fbd75705b91aec509823d41db595a38b79819e0f2e9c85eecdc7429c3159d8070604a3f4b4425aaa6094d7bcac147f52c89181ce9",
    "linux.x86_64": "5bccbed65a94b82c7c319fdb15719ee8113a6e503976cc54e16f1c61fe95f3d74e5e40b8449b5bb89ff7f424574c20af01a4f5ef08b389e4dc338b245185b0b9",
}
GAME_SHA = "7057634bf0309cc8ca9eb07d0cd1886904b12babb8c3327b49fda476303ef32e"
VERSION = "RC8"
# Canonical relative-path, size and SHA-256 map of the two verified official packages.
ENGINE_INDEX = "d99c3ef3be1c1779f7db018cdd6c547d08a3b5985cb26330c382a365c89849cb"
PIN = "ab8c04150ee3138027b893215d0c68afb3a4c7ee"
TIMESTAMP = (2026, 12, 31, 12, 0, 0)
PLAYWRIGHT = "1.66.1"
PERMITTED_BRIDGE = (
    "World-Circuit.html", "bridge.cjs", "observer.cjs", "README.md",
    "package.json", "package-lock.json", "PLAYWRIGHT-CORE-LICENSE", "PLAYWRIGHT-CORE-NOTICE",
)

def require(condition, what):
    if not condition:
        raise ValueError(what)

def digest(path, function=hashlib.sha256):
    result = function()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            result.update(chunk)
    return result.hexdigest()

def write_json(file, data):
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_text(json.dumps(data, indent=2, sort_keys=True, ensure_ascii=False) + "\n", encoding="utf-8")

def paths(tree):
    for path in sorted(tree.rglob("*")):
        if ".git" in path.parts:
            continue
        require(not path.is_symlink(), "Unexpected symbolic link " + path.name)
        if path.is_file():
            yield path

def unpack(zip_path, to, section=None):
    """All supplied ZIPs have ordinary files. Preserve executable flags."""
    with zipfile.ZipFile(zip_path) as src:
        for item in src.infolist():
            rel = PurePosixPath(item.filename)
            require(not rel.is_absolute() and ".." not in rel.parts and "\\" not in item.filename and
                    not stat.S_ISLNK(item.external_attr >> 16), item.filename)
            if item.is_dir():
                continue
            dest = to / rel
            if section == "linux.x86_64":
                require(str(rel) == "Godot_v4.5.1-stable_linux.x86_64", str(rel))
                dest = to / "godot"
            if section == "macos.universal":
                require(rel.parts[0] == "Godot.app", str(rel))
            dest.parent.mkdir(exist_ok=True, parents=True)
            with src.open(item) as source, dest.open("xb") as output:
                shutil.copyfileobj(source, output, length=1024*1024)
            dest.chmod(0o700 if (item.external_attr >> 16) & 0o111 else 0o600)

def archive(tree, out, prefix=""):
    """Stable order, metadata and permissions, independent of local mtimes."""
    data = list(paths(tree))
    require(out.resolve().parent != tree.resolve(), "Write the archive outside the tree")
    with zipfile.ZipFile(out, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=True) as z:
        for file in data:
            name = prefix + file.relative_to(tree).as_posix()
            info = zipfile.ZipInfo(name, TIMESTAMP)
            info.create_system = 3
            info.external_attr = (stat.S_IFREG | (0o700 if file.stat().st_mode & 0o111 else 0o600)) << 16
            info.compress_type = zipfile.ZIP_STORED if file.suffix in {".zip", ".ogv", ".png", ".jpg"} else zipfile.ZIP_DEFLATED
            with z.open(info, "w", force_zip64=False) as dst, file.open("rb") as src:
                shutil.copyfileobj(src, dst, length=1024*1024)

def copy(source, dest):
    require(source.is_file() and not source.is_symlink(), str(source))
    dest.parent.mkdir(exist_ok=True, parents=True)
    require(not dest.exists(), "Target exists " + str(dest))
    shutil.copyfile(source, dest)
    dest.chmod(0o700 if source.stat().st_mode & 0o111 else 0o600)

def duplicate(tree, out):
    for p in paths(tree):
        copy(p, out / p.relative_to(tree))

def listing(root, ignore=()):
    return {p.relative_to(root).as_posix(): [p.stat().st_size, digest(p)]
            for p in paths(root) if p.relative_to(root).as_posix() not in ignore}

def assemble(out, runtime, installed=None):
    """Assemble native playable files with a separately verified runtime."""
    require(not out.exists(), "Provide an unused destination")
    out.mkdir(parents=True)
    require(digest(NATIVE / "bridge/World-Circuit.html") == GAME_SHA, "Arcade differs from RC6")
    if (ROOT / "Release/World-Circuit.html").is_file():
        require(digest(ROOT / "Release/World-Circuit.html") == GAME_SHA, "RC6 rollback changed")
    duplicate(NATIVE / "project", out / "project")
    for name in PERMITTED_BRIDGE:
        copy(NATIVE/"bridge"/name, out/"bridge"/name)
    if installed:
        duplicate(installed / "Engine", out / "Engine")
        deps = installed / "bridge/node_modules/playwright-core"
    else:
        for name, sha512 in TOOLCHAINS.items():
            stem = "Godot_v4.5.1-stable_" + name + ".zip"
            zip_path = runtime / stem
            if not zip_path.is_file():
                zip_path = runtime / (stem + ".official")
            require(digest(zip_path, hashlib.sha512) == sha512, "Godot distribution mismatch " + stem)
            unpack(zip_path, out/"Engine", name)
        deps = NATIVE / "bridge/node_modules/playwright-core"
    require(json.loads((deps / "package.json").read_text())["version"] == PLAYWRIGHT, "Playwright version")
    duplicate(deps, out / "bridge/node_modules/playwright-core")
    require(listing(out / "bridge/node_modules/playwright-core") ==
            json.loads((NATIVE/"tools/dependency-files.json").read_text()), "Offline bridge dependency mismatch")
    for name in ("Godot.app/Contents/MacOS/Godot","godot"):
        require((out/"Engine"/name).is_file(), "Missing engine "+name)
        (out/"Engine"/name).chmod(0o700)
    for name in ("Play.command","Play.sh"):
        copy(NATIVE/"launch/Play.command",out/name)
        (out/name).chmod(0o700)
    for name in ("GODOT-NOTICES.txt","CREDITS.md"):
        copy(NATIVE/"docs"/name, out/"Notices"/name)
    copy(NATIVE/"project/fonts/OFL.txt", out/"Notices/OFL.txt")
    copy(NATIVE/"tools/verify.py", out/"verify.py")
    files = listing(out)
    engines = {name: record for name,record in files.items() if name.startswith("Engine/")}
    inventory = json.dumps(engines,sort_keys=True,separators=(",",":")).encode()
    require(hashlib.sha256(inventory).hexdigest()==ENGINE_INDEX, "Engine differs from pinned distributions")
    write_json(out/"Runtime.json", dict(schema="wc-native-kit/1", revision=VERSION, arcade_sha256=GAME_SHA,
               previous=PIN, engine_distributions_sha512=TOOLCHAINS, playwright=PLAYWRIGHT, files=files))

if __name__ == "__main__":
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=Path)
    method = parser.add_mutually_exclusive_group(required=True)
    method.add_argument("--toolchain", type=Path, help="Official Godot ZIP folder. Also supply the pinned playwright-core in native/bridge/node_modules.")
    method.add_argument("--reuse", type=Path, help="Existing extracted desktop kit with Engine and bridge/node_modules")
    options = parser.parse_args()
    if options.reuse:
        source = options.reuse.resolve()
        require((source / "Runtime.json").is_file(), "Missing runtime index")
        baseline = json.loads((source / "Runtime.json").read_text())
        for name, record in baseline["files"].items():
            if not name.startswith(("Engine/", "bridge/node_modules/")):
                continue
            require(".." not in Path(name).parts and digest(source / name) == record[1], "Runtime digest mismatch")
    assemble(options.out.resolve(), options.toolchain, options.reuse)
    print("Desktop kit built", digest(options.out / "Runtime.json"))
