#!/usr/bin/env python3
"""Verify the fictional Gnus exercises in a trusted, extracted owner or macOS kit.

Run on macOS with --stage PATH. No alternate messages, scripts or services
are accepted. Only the checked rehearsal inputs are copied to scratch space.
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

import local_kit
import mac_archive

LOCAL = "LOCAL-MANIFEST.json"
PUBLIC = "native/MANIFEST.json"
GNUS = "native/partners/gnus"
FIXTURE = "native/project/partners/gnus-rehearsal.json"
SANDBOX = "/usr/bin/sandbox-exec"
PROFILE = "(version 1)(allow default)(deny network*)"
# Review changes to these five inputs before admitting another revision.
# The pinned run.py also fixes the manifest digest of the 52-file vendor tree.
PINS = {
    GNUS + "/run.py": "09bbd15f8d4b3b349a48ff6a4ba90318b09f1680e88f8384cf638a84ecca54a6",
    GNUS + "/service.py": "b4b39020027636effcca59142a539e71b31f4e4f18f951cc3dd577c4378fdd5f",
    GNUS + "/service.el": "6af437e3b732cb75563fff66ec1410c618d58e79df91d74d8d53929ac8ac343f",
    "native/project/partners/mail_io.gd": "531733210c3b1a6bf61cbe9ee4de37fd75c68b068484bebd38049da19e4963a5",
    FIXTURE: "4e0288ebd4c4572d3f9a12d34571fddd63d370423991c6514b9982d1f907b158",
}


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ValueError(message)


def inventory(stage: Path) -> dict:
    """Verify the full stage and its nested local inventory before any rehearsal."""
    require(stage.is_dir() and not stage.is_symlink(), "invalid stage")
    data, _ = local_kit.read_regular(stage, LOCAL, single_link=True)
    manifest = json.loads(data)
    require(manifest["schema"] == local_kit.SCHEMA and
            bool(re.fullmatch("[0-9a-f]{40}(?:[0-9a-f]{24})?", manifest["revision"])), "invalid revision")
    mac = stage / mac_archive.MANIFEST_NAME
    if mac.exists():
        outer, files = mac_archive.load_inventory(stage)
        require(outer["revision"] == manifest["revision"] and
                outer["local_stage_manifest"]["sha256"] == local_kit.digest(data), "wrong macOS stage")
        actual = {name for name in files if not name.startswith("native/Engine/Godot.app/")}
        actual.remove("Play.command")
    else:
        actual = set()
        for path in stage.rglob("*"):
            require(not path.is_symlink(), "linked input")
            if not path.is_dir():
                actual.add(path.relative_to(stage).as_posix())
    rows = manifest["files"]
    names = {row["path"] for row in rows}
    require(len(names) == len(rows) and LOCAL not in names and names | {LOCAL} == actual,
            "unexpected or missing files")
    for row in rows:
        path = mac_archive.regular_file(stage, row["path"])
        info = path.stat()
        require(info.st_nlink == 1 and info.st_size == row["size"] and
                stat.S_IMODE(info.st_mode) == int(row["mode"], 8) & 0o777 and
                mac_archive.sha256_file(path) == row["sha256"], "inventory mismatch")
    public, _ = local_kit.read_regular(stage, PUBLIC, single_link=True)
    require(manifest["public_manifest"] == {"path": PUBLIC, "sha256": local_kit.digest(public)} and
            json.loads(public)["revision"] == manifest["revision"], "wrong public manifest")
    return manifest


def prepare(stage: Path, scratch: Path, manifest: dict) -> list[dict]:
    """Never execute an input solely because its own inventory says it is valid."""
    checked = {}
    for name, expected in PINS.items():
        data, _ = local_kit.read_regular(stage, name, single_link=True)
        require(local_kit.digest(data) == expected, "unrecognized rehearsal source")
        checked[name] = data
    vendor = local_kit.gnus_files(stage, checked[GNUS + "/run.py"])
    require(len(vendor) == 53 and manifest["gnus_workbench"] == {
        "present": True, "status": "verified", "local_only": True,
        "version": local_kit.GNUS_VERSION, "files": 53,
        "manifest_sha256": local_kit.digest(vendor[local_kit.GNUS_MANIFEST][0]),
    }, "unverified vendor")
    checked.update({name: pair[0] for name, pair in vendor.items()})
    for name, data in checked.items():
        path = local_kit.safe_path(scratch, name)
        path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        with path.open("xb") as dest:
            dest.write(data)
    return json.loads(checked[FIXTURE])["threads"]


def invoke(scratch: Path, session: Path, action: str, target: str = "") -> dict:
    """Use the pinned batch service in a fresh environment. Never retry without the sandbox."""
    request, response = session / "request.json", session / "response.json"
    request.write_text(json.dumps({"kind": action, "id": target}), encoding="utf-8")
    response.unlink(missing_ok=True)
    env = {
        "HOME": str(session), "CFFIXED_USER_HOME": str(session), "TMPDIR": str(session),
        "PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8",
    }
    subprocess.run([
        SANDBOX, "-p", PROFILE, sys.executable, "-B", "-s", "-S", str(scratch / GNUS / "service.py"),
        "--session", str(session), "--request", str(request), "--response", str(response),
        "--excerpts", str(scratch / FIXTURE),
    ], env=env, cwd=session, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL, check=True, timeout=60)
    result = json.loads(response.read_bytes())
    require(result["schema"] == "wc.gnus.service/1" and result["ready_for_use"] is True
            and result["offline"] is True and result["network"] is False and result["sending"] is False
            and result["action"] == action and result["selected"] == target
            and bool(re.fullmatch(r"GNU Emacs [0-9.]+ · Gnus -Q", result["runtime"])),
            "unexpected service response")
    return result


def section(result: dict, kind: str) -> dict:
    matches = [row for row in result["sections"] if row["kind"] == kind]
    require(len(matches) == 1, "missing or duplicate section")
    return matches[0]


def exercise(scratch: Path, session: Path, thread: dict, expected: dict) -> str:
    tid = thread["id"]
    start = invoke(scratch, session, "begin")
    unread = {mid for ids in expected.values() for mid in ids}
    require(len(start["threads"]) == 3 and {t["id"]: t["message_ids"] for t in start["threads"]} == expected
            and len(unread) == 5 and set(start["unread_message_ids"]) == unread, "unexpected initial summary")
    selected = section(invoke(scratch, session, "select", tid), "focus")["item"]
    require(selected["id"] == tid and selected["selected"] is True, "wrong thread")
    rendered = set()
    for message in thread["messages"]:
        mid = message["id"]
        result = invoke(scratch, session, "read", mid)
        article = section(result, "article")["item"]
        unread.remove(mid)
        require(article["id"] == mid and article["thread_id"] == tid and
                article["message_id"] and article["message_id"] not in rendered and
                article["from"] == message["from"] and article["workbench_header"].strip() and
                " ".join(article["text"].split()).endswith(" ".join(message["body"].split())) and
                set(result["unread_message_ids"]) == unread, "article verification failed")
        rendered.add(article["message_id"])

    # The fixed service appends an article to this isolated session, without delivery.
    submitted = invoke(scratch, session, "submit", tid)
    after = {t["id"]: t["message_ids"] for t in submitted["threads"]}
    receipt_id = after[tid][-1]
    require(bool(re.fullmatch("receipt-[1-9][0-9]*", receipt_id)) and
            after == {**expected, tid: expected[tid] + [receipt_id]}, "missing new receipt")
    items = section(invoke(scratch, session, "receipts"), "receipts")["items"]
    require(len(items) == 1 and items[0]["id"] == receipt_id and items[0]["thread_id"] == tid and
            items[0]["message_id"] and items[0]["message_id"] not in rendered and
            items[0]["from"] == "Lion" and items[0]["workbench_header"].strip() and
            items[0]["subject"] == "Local simulated submission: " + thread["subject"] and
            "No message was sent or delivered." in items[0]["text"], "wrong local receipt")
    returned = invoke(scratch, session, "return")
    state = json.loads((session / "state.json").read_bytes())
    require(len(returned["sections"]) == 1 and section(returned, "summary")["text"].strip() and
            state["view"] == "summary" and state["selected"] == tid and
            state["read"] == dict.fromkeys(expected[tid], True) and len(state["receipts"]) == 1 and
            state["receipts"][0]["id"] == receipt_id and state["receipts"][0]["thread_id"] == tid,
            "failed to return to summary")
    return start["runtime"]


def smoke(stage: Path) -> dict:
    require(sys.platform == "darwin" and os.access(SANDBOX, os.X_OK), "macOS sandbox required")
    manifest = inventory(stage)
    with tempfile.TemporaryDirectory(prefix="wc-gnus-", dir="/tmp") as tmp:
        scratch = Path(tmp).resolve()
        threads = prepare(stage, scratch, manifest)
        expected = {t["id"]: [m["id"] for m in t["messages"]] for t in threads}
        root = scratch / "native/out/gnus"
        root.mkdir(parents=True)
        runtimes = set()
        for thread in threads:
            with tempfile.TemporaryDirectory(dir=root) as session:
                runtimes.add(exercise(scratch, Path(session), thread, expected))
        require(len(runtimes) == 1, "inconsistent Emacs runtime")
    return {
        "status": "PASS", "revision": manifest["revision"], "runtime": runtimes.pop(),
        "fixture_sha256": PINS[FIXTURE], "exercises": len(threads),
        "articles": sum(map(len, expected.values())), "receipts": len(threads),
        "returned": len(threads), "network_blocked_by_macos_sandbox": True,
        "network": False, "sending": False,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", type=Path, required=True)
    args = parser.parse_args(argv)
    try:
        report = smoke(args.stage)
    except (OSError, ValueError, LookupError, TypeError, AttributeError, subprocess.SubprocessError):
        print("smoke-gnus: kit, sandbox or fictional exercise verification failed", file=sys.stderr)
        return 2
    print(json.dumps(report, sort_keys=True))
    return 0


if __name__ == "__main__":
    sys.exit(main())
