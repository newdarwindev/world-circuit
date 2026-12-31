extends SceneTree
## Headless checks for the approved local Conduit handoff and fallback label.

const Desk := preload("res://partners/conduit_desk.gd")

class SessionStub extends RefCounted:
	var mode := "stage"
	var instant := 2.5
	var score := 6

class RoomStub extends RefCounted:
	var s := SessionStub.new()

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var desk = Desk.new()
	var room := RoomStub.new()
	var room_payload_bytes := 0
	if not desk.inspect_room(room):
		failures.append("room-state Wasm handoff failed: " + desk.message)
	elif desk.last_report.get("inputKind", "") != "room-state":
		failures.append("room-state handoff lost its source label")
	elif int(desk.last_report.get("sourceFrame", -1)) != 150:
		failures.append("room-state frame number was not bounded and preserved")
	elif int(desk.last_report.get("payloadBytes", 999999)) > 4096:
		failures.append("room-state payload exceeded its bound")
	else:
		room_payload_bytes = int(desk.last_report.get("payloadBytes", 0))
		var checks: Dictionary = desk.last_report.get("checks", {})
		var lkl: Dictionary = checks.get("lkl", {})
		var destination: Dictionary = desk.last_report.get("destination", {})
		var frame: Dictionary = destination.get("frame", {})
		if not bool(lkl.get("exactReadback", false)) or not bool(lkl.get("shortCapacityRejected", false)):
			failures.append("original LKL exact readback or short-capacity check did not pass")
		if int(frame.get("width", 0)) != 1024 or int(frame.get("height", 0)) != 576 or int(frame.get("surfaceId", 0)) != 3:
			failures.append("original GX logical frame-size result did not match the room profile")

	if not desk.inspect_room(null):
		failures.append("approved fallback fixture failed: " + desk.message)
	elif desk.last_report.get("inputKind", "") != "approved-fallback":
		failures.append("missing room input was not labeled as an approved fallback")
	elif int(desk.last_report.get("sourceFrame", -1)) != 0:
		failures.append("fallback frame did not use its pinned initial state")

	var bad := {
		"schema": "wc-conduit-handoff/1", "inputKind": "room-state", "scene": "stage",
		"frame": 1, "score": 0, "viewport": {"width": 1024, "height": 576},
		"scale120": 120, "fixtureRevision": "0".repeat(64),
	}
	if desk.inspect_payload(bad):
		failures.append("unpinned fixture revision was accepted")
	elif not desk.message.to_lower().contains("revision"):
		failures.append("revision failure was not human-readable")

	print(JSON.stringify({
		"schema": "wc-conduit-desk-qa/1",
		"status": "PASS" if failures.is_empty() else "FAIL",
		"checks": ["pinned room-state handoff", "approved fallback label", "source revision rejection"],
		"room_payload_bytes": room_payload_bytes,
		"failures": failures,
	}))
	quit(0 if failures.is_empty() else 1)
