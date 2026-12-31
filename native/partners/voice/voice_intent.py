#!/usr/bin/env python3
"""Offline, constrained speech-to-intent for bounded PCM WAV inputs."""

from __future__ import annotations

import argparse
import json
import re
import sys
import wave
from pathlib import Path
from typing import Any, Dict, Iterable, Optional
import warnings

warnings.filterwarnings("ignore", message=r"urllib3 v2 only supports OpenSSL.*")

from vosk import KaldiRecognizer, Model, SetLogLevel


SAMPLE_RATE = 16_000
MAX_SECONDS = 5.0
MAX_FRAMES = int(SAMPLE_RATE * MAX_SECONDS)
MIN_CONFIDENCE = 0.76
MAX_TRANSCRIPT_CHARS = 120

def _phrases() -> dict[str, dict[str, str]]:
    """Small, closed English command grammar. Values are data, never code."""
    phrases: dict[str, dict[str, str]] = {}

    def add(action: str, target: str, *forms: str) -> None:
        for form in forms:
            phrases[form] = {"action": action, "target": target}

    add("meeting", "", "start meeting", "begin meeting")
    add("show", "deck", "show deck", "open deck", "display deck")
    add("show", "mail", "show mail", "open mail", "display mail")
    add("close", "feed-a", "close feed a", "close screen a")
    add("close", "feed-b", "close feed b", "close screen b")
    add("switch", "board", "switch board", "show board", "open board")
    add("hand-over", "deck", "pass the deck", "hand over the deck")
    add("gesture", "wave", "wave", "make a wave")
    add("gesture", "bow", "bow", "make a bow")
    add("apply", "amber", "apply amber", "choose amber")
    add("discard", "draft", "discard draft", "remove draft")
    add("restore", "blue", "restore blue", "choose blue")
    add("cue", "next", "next cue", "advance cue")
    add("transport", "pause", "pause", "pause rehearsal")
    add("transport", "resume", "resume", "continue rehearsal")
    add("transport", "stop", "stop rehearsal", "end rehearsal")
    add("show", "paper", "show paper", "open paper")
    add("write", "note", "write a note", "make a note")
    add("show", "screen", "show screen", "open screen")
    add("count", "beads", "count beads", "show bead count")
    for category in ("show", "close", "switch", "gesture", "apply", "discard", "restore", "cue", "transport", "count"):
        add("category", category, category)
    for target in ("deck", "mail", "paper", "screen", "left screen", "right screen", "screen a", "screen b", "board", "feed a", "feed b", "lion", "tiger", "bear", "panda", "otter", "wolf", "fox", "cat", "leopard", "bat", "frog", "beetle", "eagle", "owl", "ganesha", "amber", "blue", "wave", "bow", "beads", "pause", "resume", "stop", "next", "draft"):
        add("target", target.replace(" ", "-"), f"target {target}")
    # Category then target: each is a complete single utterance in the grammar.
    for action, targets in {
        "show": ("deck", "mail", "paper", "screen", "board", "left screen", "right screen", "screen a", "screen b",
                 "lion", "eagle", "owl", "tiger", "bear", "panda", "otter", "wolf", "fox", "cat", "leopard", "bat", "frog", "beetle", "ganesha"),
        "close": ("feed a", "feed b", "screen a", "screen b"),
        "gesture": ("wave", "bow"),
        "apply": ("amber", "blue"),
        "restore": ("amber", "blue"),
        "count": ("beads",),
    }.items():
        for target in targets:
            normalized_target = target.replace(" ", "-")
            add(action, normalized_target, f"{action} {target}", f"{action} the {target}")
    return phrases


INTENTS = _phrases()
GRAMMAR = json.dumps(list(INTENTS.keys()) + ["[unk]"])
NORMALIZE = re.compile(r"[^a-z0-9]+")


def normalized(text: str) -> str:
    return " ".join(NORMALIZE.sub(" ", text.lower()).split())


def result_for(model: Model, wav_path: str) -> Dict[str, Any]:
    result: Dict[str, Any] = {
        "match": False,
        "command": None,
        "action": None,
        "target": None,
        "transcript": "",
        "confidence": None,
    }
    try:
        with wave.open(wav_path, "rb") as source:
            if (
                source.getnchannels() != 1
                or source.getsampwidth() != 2
                or source.getframerate() != SAMPLE_RATE
                or source.getcomptype() != "NONE"
            ):
                result["error"] = "wav-must-be-mono-16khz-pcm16"
                return result
            frame_count = source.getnframes()
            if frame_count <= 0:
                result["error"] = "empty-wav"
                return result
            if frame_count > MAX_FRAMES:
                result["error"] = "wav-over-5-seconds"
                return result
            pcm = source.readframes(frame_count)
    except (OSError, EOFError, wave.Error):
        result["error"] = "wav-unreadable"
        return result

    recognizer = KaldiRecognizer(model, SAMPLE_RATE, GRAMMAR)
    recognizer.SetWords(True)
    recognizer.AcceptWaveform(pcm)
    try:
        decoded = json.loads(recognizer.FinalResult())
    except (ValueError, TypeError):
        result["error"] = "recognizer-result-invalid"
        return result

    text = str(decoded.get("text", ""))
    text = " ".join(text.split())[:MAX_TRANSCRIPT_CHARS]
    result["transcript"] = text
    phrase = normalized(text)
    words = decoded.get("result", [])
    if isinstance(words, list) and words:
        confidences = [
            float(word["conf"])
            for word in words
            if isinstance(word, dict)
            and isinstance(word.get("conf"), (int, float))
            and 0.0 <= float(word["conf"]) <= 1.0
        ]
        if confidences:
            result["confidence"] = sum(confidences) / len(confidences)

    command = INTENTS.get(phrase)
    if command is None:
        return result
    if result["confidence"] is None or result["confidence"] < MIN_CONFIDENCE:
        return result
    result["match"] = True
    result["command"] = command["action"] + (":" + command["target"] if command["target"] else "")
    result["action"] = command["action"]
    result["target"] = command["target"]
    return result


def model_path() -> Path:
    return Path(__file__).resolve().parent / "model" / "vosk-model-small-en-us-0.15"


def emit(payload: Dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=True, separators=(",", ":")) + "\n")
    sys.stdout.flush()


def serve(model: Model) -> int:
    for line in sys.stdin:
        if len(line) > 8192:
            emit({"match": False, "command": None, "transcript": "", "confidence": None, "error": "request-too-large"})
            continue
        try:
            request = json.loads(line)
        except (ValueError, TypeError):
            emit({"match": False, "command": None, "transcript": "", "confidence": None, "error": "invalid-json"})
            continue
        wav_path = request.get("wav") if isinstance(request, dict) else None
        if not isinstance(wav_path, str) or not wav_path or len(wav_path) > 2048:
            emit({"match": False, "command": None, "transcript": "", "confidence": None, "error": "wav-path-required"})
            continue
        emit(result_for(model, wav_path))
    return 0


def main(argv: Optional[Iterable[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("wav", nargs="*", help="one or more mono 16 kHz PCM16 WAV files, each no longer than five seconds")
    parser.add_argument("--serve", action="store_true", help="read JSONL requests {\"wav\": \"path\"} from stdin")
    args = parser.parse_args(argv)
    if args.serve == bool(args.wav):
        parser.error("supply WAV paths, or use --serve; do not combine them")
    path = model_path()
    if not path.is_dir():
        if args.serve:
            for _ in sys.stdin:
                emit({"match": False, "command": None, "transcript": "", "confidence": None, "error": "model-unavailable"})
        else:
            for _ in args.wav:
                emit({"match": False, "command": None, "transcript": "", "confidence": None, "error": "model-unavailable"})
        return 2
    SetLogLevel(-1)
    model = Model(str(path))
    if args.serve:
        return serve(model)
    for wav_path in args.wav:
        emit(result_for(model, wav_path))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
