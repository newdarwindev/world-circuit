#!/usr/bin/env python3
"""One-command bridge to a fresh, isolated native Gnus session.

Reviewed excerpts are read from an owner-controlled local file. They are never
copied into the repository or written to logs. Every command runs GNU Emacs
with -Q and the pinned local Workbench package.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
from typing import Any

import run as baseline

SCHEMA = "wc-reviewed-excerpts/1"
OUT_ROOT = baseline.ROOT / "out" / "gnus"
DEFAULT_INPUT = baseline.ROOT / "local-inputs" / "gnus" / "reviewed-excerpts.json"
MAX_THREADS = 32
MAX_MESSAGES = 96
MAX_BODY = 20_000
ID_RE = re.compile(r"\A[A-Za-z0-9_-]{1,64}\Z")


def _private_dir(path: Path) -> Path:
    path = path.expanduser()
    if path.is_symlink():
        raise ValueError("session path cannot be a symbolic link")
    path.mkdir(mode=0o700, parents=True, exist_ok=True)
    path = path.resolve(strict=True)
    root = OUT_ROOT.resolve(strict=True)
    try:
        path.relative_to(root)
    except ValueError as exc:
        raise ValueError("session path must stay under native/out/gnus") from exc
    if not path.is_dir():
        raise ValueError("session path is not a directory")
    os.chmod(path, 0o700)
    return path


def _read_excerpts(path: Path) -> list[dict[str, Any]]:
    if path.is_symlink() or not path.is_file():
        raise ValueError("reviewed excerpt file is unavailable or linked")
    if path.stat().st_size > 512 * 1024:
        raise ValueError("reviewed excerpt file exceeds 512 KiB")
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or data.get("schema") != SCHEMA:
        raise ValueError("reviewed excerpt schema is not wc-reviewed-excerpts/1")
    threads = data.get("threads")
    if not isinstance(threads, list) or not 1 <= len(threads) <= MAX_THREADS:
        raise ValueError("reviewed excerpts must contain 1–32 threads")
    seen_threads: set[str] = set()
    seen_messages: set[str] = set()
    count = 0
    total = 0
    clean: list[dict[str, Any]] = []
    for thread in threads:
        if not isinstance(thread, dict):
            raise ValueError("each reviewed thread must be an object")
        tid, subject, messages = thread.get("id"), thread.get("subject"), thread.get("messages")
        if not isinstance(tid, str) or not ID_RE.fullmatch(tid) or tid in seen_threads:
            raise ValueError("thread IDs must be unique simple identifiers")
        if not isinstance(subject, str) or not subject.strip() or len(subject) > 240 or any(c in subject for c in "\r\n\0"):
            raise ValueError(f"thread {tid} has an invalid subject")
        if not isinstance(messages, list) or not 1 <= len(messages) <= 24:
            raise ValueError(f"thread {tid} must contain 1–24 messages")
        seen_threads.add(tid)
        clean_messages = []
        for msg in messages:
            if not isinstance(msg, dict):
                raise ValueError(f"thread {tid} contains a non-object message")
            mid, author, body = msg.get("id"), msg.get("from"), msg.get("body")
            if not isinstance(mid, str) or not ID_RE.fullmatch(mid) or mid in seen_messages:
                raise ValueError("message IDs must be unique simple identifiers")
            if not isinstance(author, str) or not author.strip() or len(author) > 80 or any(c in author for c in "\r\n<>\0"):
                raise ValueError(f"message {mid} has an invalid From label")
            if not isinstance(body, str) or not body.strip() or len(body) > MAX_BODY or "\0" in body or "\r" in body:
                raise ValueError(f"message {mid} has an invalid plain-text body")
            read = msg.get("read", False)
            if not isinstance(read, bool):
                raise ValueError(f"message {mid} read must be boolean")
            seen_messages.add(mid)
            clean_messages.append({"id": mid, "from": author, "body": body, "read": read})
            count += 1
            total += len(body.encode("utf-8"))
        clean.append({"id": tid, "subject": subject, "messages": clean_messages})
    if count > MAX_MESSAGES or total > 384 * 1024:
        raise ValueError("reviewed excerpts exceed the message or text budget")
    return clean


def _state_path(session: Path) -> Path:
    return session / "state.json"


def _read_state(session: Path) -> dict[str, Any]:
    path = _state_path(session)
    if not path.exists():
        return {"read": {}, "receipts": [], "view": "summary", "selected": ""}
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 256 * 1024:
        raise ValueError("session state is invalid")
    state = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(state, dict) or not isinstance(state.get("read"), dict) or not isinstance(state.get("receipts"), list):
        raise ValueError("session state schema is invalid")
    return state


def _write_json(path: Path, value: Any) -> None:
    temp = path.with_name(path.name + ".pending")
    temp.write_text(json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    os.chmod(temp, 0o600)
    os.replace(temp, path)
    os.chmod(path, 0o600)


def _emacs() -> Path:
    fixed = Path("/opt/homebrew/bin/emacs")
    found = fixed if fixed.is_file() else (Path(shutil.which("emacs")) if shutil.which("emacs") else None)
    if found is None or not found.is_file():
        raise RuntimeError("GNU Emacs is required; no offline fallback is available")
    return found


def _apply_action(excerpts: list[dict[str, Any]], state: dict[str, Any], command: dict[str, Any]) -> None:
    kind = command.get("kind")
    target = command.get("id", "")
    allowed = {"begin", "summary", "return", "triage", "focus", "select", "read", "unread", "submit", "receipts"}
    if kind not in allowed:
        raise ValueError("unsupported mail command")
    all_ids = {m["id"] for t in excerpts for m in t["messages"]}
    thread_ids = {t["id"] for t in excerpts}
    if kind in {"select", "focus", "read", "unread", "submit"} and target not in all_ids | thread_ids:
        raise ValueError("unknown thread or message ID")
    if kind in {"select", "focus"}:
        state["selected"] = target
    if kind in {"summary", "return", "triage", "receipts"}:
        state["view"] = "summary" if kind == "return" else kind
    if kind == "read":
        state.setdefault("read", {})[target] = True
    elif kind == "unread":
        state.setdefault("read", {})[target] = False
    elif kind == "submit":
        thread = next((t for t in excerpts if t["id"] == target), None)
        if thread is None:
            thread = next((t for t in excerpts if any(m["id"] == target for m in t["messages"])), None)
        if thread is None:
            raise ValueError("submission target has no source thread")
        receipt_id = f"receipt-{len(state.get('receipts', [])) + 1}"
        state.setdefault("receipts", []).append({
            "id": receipt_id, "thread_id": thread["id"], "subject": "Local simulated submission: " + thread["subject"],
            "from": "Lion", "body": "This response was submitted to the local World Circuit rehearsal only. No message was sent or delivered.",
        })
        state["selected"] = thread["id"]
        state["view"] = "receipts"


def _fixture(excerpts: list[dict[str, Any]], state: dict[str, Any]) -> dict[str, Any]:
    by_id = state.get("read", {})
    threads = []
    native_ids: dict[str, str] = {}
    counter = 0
    for thread in excerpts:
        for message in thread["messages"]:
            counter += 1
            native_ids[message["id"]] = f"m-{counter:04d}"
    for receipt in state.get("receipts", []):
        counter += 1
        native_ids[receipt["id"]] = f"m-{counter:04d}"
    for ti, thread in enumerate(excerpts):
        msgs = []
        for mi, msg in enumerate(thread["messages"]):
            msgs.append({
                "id": native_ids[msg["id"]], "source_id": msg["id"], "author": msg["from"],
                "address": f"{msg['id']}@example.invalid",
                "time": f"{(9 + (ti * 2 + mi) // 60) % 24:02d}:{(ti * 2 + mi) % 60:02d}",
                "subject": thread["subject"] if mi == 0 else "Re: " + thread["subject"],
                "body": msg["body"], "excerpt": msg["body"].splitlines()[0][:120],
                "read": bool(by_id.get(msg["id"], msg["read"])), "hints": [],
            })
        threads.append({"id": thread["id"], "group": "Infrastructure", "root": msgs[0]["id"], "refs": [], "phase": "Reviewed excerpt", "observed": msgs[0]["time"], "messages": msgs})
    for receipt in state.get("receipts", []):
        thread = next((t for t in threads if t["id"] == receipt["thread_id"]), None)
        if thread is None:
            continue
        thread["messages"].append({
            "id": native_ids[receipt["id"]], "source_id": receipt["id"], "author": receipt["from"], "address": "lion@example.invalid",
            "time": "18:00", "subject": receipt["subject"], "body": receipt["body"],
            "excerpt": receipt["body"], "read": True, "hints": [],
        })
    return {"threads": threads}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--session", required=True)
    parser.add_argument("--request", required=True)
    parser.add_argument("--response", required=True)
    parser.add_argument("--excerpts")
    args = parser.parse_args()
    os.umask(0o077)
    response_path = Path(args.response).expanduser()
    try:
        baseline.verify_vendor()
        session = _private_dir(Path(args.session))
        if response_path.is_symlink() or not response_path.resolve().is_relative_to(session):
            raise ValueError("response must stay under the private session directory")
        request_path = Path(args.request).expanduser()
        if request_path.is_symlink() or not request_path.resolve().is_relative_to(session):
            raise ValueError("request must stay under the private session directory")
        command = json.loads(request_path.read_text(encoding="utf-8"))
        if not isinstance(command, dict):
            raise ValueError("command must be a JSON object")
        input_path = Path(args.excerpts or os.environ.get("WC_GNUS_EXCERPTS", str(DEFAULT_INPUT))).expanduser()
        excerpts = _read_excerpts(input_path)
        state = _read_state(session)
        _apply_action(excerpts, state, command)
        fixture = _fixture(excerpts, state)
        home = Path(tempfile.mkdtemp(prefix="emacs-", dir=session))
        os.chmod(home, 0o700)
        fixture_path, raw_path = session / "fixture.json", session / "native.json"
        _write_json(fixture_path, fixture)
        env = {
            "HOME": str(home), "GFW_LAB_HOME": str(home),
            "WC_GNUS_FIXTURE": str(fixture_path), "WC_GNUS_RAW_OUT": str(raw_path),
            "WC_GNUS_ACTION": str(command["kind"]), "WC_GNUS_TARGET": str(command.get("id", "")),
            "PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8",
        }
        try:
            proc = subprocess.run(
                [str(_emacs()), "-Q", "--batch", "-L", str(baseline.VENDOR / "native"), "-l", str(Path(__file__).with_name("service.el"))],
                cwd=home, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                timeout=45, check=False,
            )
            if proc.returncode != 0 or not raw_path.is_file():
                raise RuntimeError("native Gnus command failed (exit %d)" % proc.returncode)
            result = json.loads(raw_path.read_text(encoding="utf-8"))
            if result.get("schema") != "wc.gnus.service/1" or not isinstance(result.get("sections"), list):
                raise RuntimeError("native Gnus returned an invalid service response")
            result.update({"ready_for_use": True, "status": "Gnus handled " + str(command["kind"]), "offline": True, "network": False, "sending": False})
            result["unread_message_ids"] = [
                message["id"]
                for thread in excerpts
                for message in thread["messages"]
                if not bool(state.get("read", {}).get(message["id"], message["read"]))
            ]
            _write_json(_state_path(session), state)
        finally:
            for path in (fixture_path, raw_path):
                try: path.unlink()
                except FileNotFoundError: pass
            shutil.rmtree(home, ignore_errors=True)
        _write_json(response_path, result)
        return 0
    except (OSError, ValueError, RuntimeError, KeyError, TypeError, json.JSONDecodeError) as exc:
        _write_json(response_path, {"schema": "wc.gnus.service/1", "ready_for_use": False, "status": str(exc), "sections": [], "threads": [], "receipts": [], "offline": True, "network": False, "sending": False})
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
