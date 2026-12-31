extends RefCounted
## Room adapter for the pinned, offline Chromium-NX/LKL/GX Wasm inspector.
## It hands only a small synthetic room-state record to a fixed local Node entry.

const INSPECTOR := "res://../partners/conduit/meeting-inspector.mjs"
const PINS := "res://../partners/conduit/source-pins.json"
const FIXTURE := "res://../partners/conduit/perspective-break.scene.json"
const MAX_PAYLOAD_BYTES := 4096
const VIEW_SIZE := Vector2i(1024, 576)
const PANEL := Color("14232c")
const PANEL_2 := Color("1b3440")
const INK := Color("f2f3ed")
const MUTED := Color("a9bec4")
const TEAL := Color("67d8c7")
const AMBER := Color("f2bd70")
const RED := Color("f08078")

var host: Control
var status := "Ready · original local Wasm is not started"
var message := "Choose Inspect to run the pinned offline LKL/GX checks."
var last_report: Dictionary = {}
var last_payload: Dictionary = {}
var running := false

func setup(target: Control) -> void:
	host = target
	if is_instance_valid(host):
		host.queue_redraw()

func _redraw() -> void:
	if is_instance_valid(host):
		host.queue_redraw()

func _fixture_revision() -> String:
	if not FileAccess.file_exists(PINS):
		return ""
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PINS))
	if not parsed is Dictionary:
		return ""
	for row in parsed.get("worldCircuitInputs", []):
		if row is Dictionary and row.get("path", "") == "src/games/perspective-break/index.html":
			var digest := String(row.get("sha256", ""))
			if digest.length() == 64 and digest.is_valid_hex_number(false):
				return digest.to_lower()
	return ""

func _fallback_payload() -> Dictionary:
	if not FileAccess.file_exists(FIXTURE):
		return {}
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	if not source is Dictionary or source.get("id", "") != "world-circuit.perspective-break.scene-v1":
		return {}
	var board: Dictionary = source.get("scene", {}).get("board", {})
	return {
		"schema": "wc-conduit-handoff/1",
		"inputKind": "approved-fallback",
		"scene": "perspective-break",
		"frame": 0,
		"score": 0,
		"viewport": {"width": int(board.get("width", 1200)), "height": int(board.get("height", 500))},
		"scale120": 120,
		"fixtureRevision": _fixture_revision(),
	}

func _room_payload(room: Object) -> Dictionary:
	if not is_instance_valid(room):
		return {}
	var session: Variant = room.get("s")
	if not session is Object:
		return {}
	var mode := String(session.get("mode"))
	if mode == "preview":
		mode = "stage"
	if mode not in ["opening", "stage", "director-cut", "zoo-shift"]:
		return {}
	var seconds := maxf(0.0, float(session.get("instant")))
	var frame := clampi(roundi(seconds * 60.0), 0, 0x7fffffff)
	var score := clampi(int(session.get("score")), -100000, 100000)
	var width := VIEW_SIZE.x
	var height := VIEW_SIZE.y
	# This handoff carries the in-world monitor. The application window also
	# contains the room, controls and player views and is a different surface.
	if room.has_method("handoff_size"):
		var size:Vector2i=room.handoff_size()
		if size.x<64 or size.y<64 or size.x>4096 or size.y>4096:return {}
		width=size.x
		height=size.y
	return {
		"schema": "wc-conduit-handoff/1",
		"inputKind": "room-state",
		"scene": mode,
		"frame": frame,
		"score": score,
		"viewport": {"width": width, "height": height},
		"scale120": 120,
		"fixtureRevision": _fixture_revision(),
	}

func inspect_room(room: Object = null) -> bool:
	var payload := _room_payload(room)
	if payload.is_empty():
		payload = _fallback_payload()
	if payload.is_empty():
		status = "FAIL · approved local input is unavailable"
		message = "Neither a room-state payload nor the pinned fallback fixture could be loaded."
		last_report = {"status": "FAIL", "message": message}
		_redraw()
		return false
	return inspect_payload(payload)

func inspect_payload(payload: Dictionary) -> bool:
	if running:
		return false
	running = true
	status = "Checking · pinned offline Conduit package"
	message = "Verifying the local source revision and bounded frame handoff."
	last_report.clear()
	_redraw()
	var encoded := Marshalls.raw_to_base64(JSON.stringify(payload).to_utf8_buffer())
	if encoded.to_utf8_buffer().size() > 8192:
		running = false
		status = "FAIL · handoff too large"
		message = "The room payload exceeded the 4 KiB source-to-destination bound."
		last_report = {"status": "FAIL", "message": message}
		_redraw()
		return false
	var script_path := ProjectSettings.globalize_path(INSPECTOR)
	if not FileAccess.file_exists(INSPECTOR):
		running = false
		status = "FAIL · local inspector missing"
		message = "The approved meeting inspector was not found beside the pinned Conduit package."
		last_report = {"status": "FAIL", "message": message}
		_redraw()
		return false
	var output: Array = []
	var started_usec := Time.get_ticks_usec()
	var exit_code := OS.execute("node", [script_path, encoded], output, true)
	var adapter_elapsed_ms := float(Time.get_ticks_usec() - started_usec) / 1000.0
	var raw := "\n".join(PackedStringArray(output)).strip_edges()
	var parsed: Variant = JSON.parse_string(raw)
	running = false
	if exit_code != 0 or not parsed is Dictionary or parsed.get("schema", "") != "wc-conduit-inspection/1":
		var detail := String(parsed.get("message", "Local Node/Wasm inspection could not start.")) if parsed is Dictionary else "The local inspector returned no readable result."
		status = "FAIL · source/revision or Wasm check failed"
		message = detail
		last_report = {"status": "FAIL", "message": detail}
		_redraw()
		return false
	last_report = parsed
	last_report["adapterElapsedMs"] = adapter_elapsed_ms
	last_payload = payload.duplicate(true)
	var passed: bool = String(parsed.get("status", "")) == "PASS"
	status = "PASS · offline Wasm checks" if passed else "FAIL · offline Wasm checks"
	message = String(parsed.get("message", "The inspector returned no summary."))
	_redraw()
	return passed

func paint(rect: Rect2) -> void:
	if not is_instance_valid(host):
		return
	host.draw_rect(rect, PANEL, true, -1.0, true)
	host.draw_rect(rect, Color("3d5861"), false, 1.0, true)
	var left := rect.position.x + 20.0
	var y := rect.position.y + 32.0
	var width := maxf(100.0, rect.size.x - 40.0)
	host.draw_string(ThemeDB.fallback_font, Vector2(left, y), "HERMES  →  CHROMIUM-NX CONDUIT", HORIZONTAL_ALIGNMENT_LEFT, width, 18, TEAL)
	y += 28.0
	host.draw_string(ThemeDB.fallback_font, Vector2(left, y), status, HORIZONTAL_ALIGNMENT_LEFT, width, 15,
		Color(RED if status.begins_with("FAIL") else (AMBER if status.begins_with("Checking") else INK)))
	y += 26.0
	for line in _wrap(message, width, 13, 3):
		host.draw_string(ThemeDB.fallback_font, Vector2(left, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, 13, MUTED)
		y += 19.0
	if not last_report.is_empty():
		var kind := "Room state" if last_report.get("inputKind", "") == "room-state" else "Approved fallback fixture"
		y += 8.0
		host.draw_string(ThemeDB.fallback_font, Vector2(left, y), "Input: " + kind, HORIZONTAL_ALIGNMENT_LEFT, width, 13, AMBER)
		y += 21.0
		var checks: Dictionary = last_report.get("checks", {})
		var lkl: Dictionary = checks.get("lkl", {})
		var frame: Dictionary = last_report.get("destination", {}).get("frame", {})
		var details := "LKL readback %d B · writes denied %d · bounds/release %s · GX %dx%d / surface %d" % [
			int(last_report.get("payloadBytes", 0)), int(lkl.get("deniedWrites", 0)),
			"pass" if bool(lkl.get("boundsRejected", false)) and bool(lkl.get("mappingReleased", false)) else "fail",
			int(frame.get("width", 0)), int(frame.get("height", 0)), int(frame.get("surfaceId", 0)),
		]
		host.draw_string(ThemeDB.fallback_font, Vector2(left, y), details, HORIZONTAL_ALIGNMENT_LEFT, width, 12, INK)
		y += 20.0
		host.draw_string(ThemeDB.fallback_font, Vector2(left, y), "Capability boundary: logical frame sizing only; no GPU pixels or live capture.", HORIZONTAL_ALIGNMENT_LEFT, width, 11, MUTED)
	else:
		y += 8.0
		host.draw_string(ThemeDB.fallback_font, Vector2(left, y), "No network · no guest boot · no GPU image claim", HORIZONTAL_ALIGNMENT_LEFT, width, 12, AMBER)

func _wrap(text: String, width: float, size: int, max_lines: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" ", false):
		var candidate := word if line.is_empty() else line + " " + word
		if ThemeDB.fallback_font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and not line.is_empty():
			out.append(line)
			line = word
		else:
			line = candidate
		if out.size() >= max_lines:
			break
	if not line.is_empty() and out.size() < max_lines:
		out.append(line)
	return out
