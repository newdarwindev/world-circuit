extends RefCounted
## Offline proposal review panel. Source metadata is verified from public files;
## proposal revisions and staging are explicitly fictional desk activity.

const CATALOG_PATH := "res://../partners/proposals/catalog.json"
const SOURCE_ROOT := "res://../../"
const PANEL := Color("15252d")
const PANEL_ALT := Color("1b343d")
const INK := Color("f3f3e9")
const MUTED := Color("a9bdc2")
const TEAL := Color("71ddc7")
const GOLD := Color("f3c174")
const RED := Color("f18a81")

var host: Control
var entries: Dictionary = {}
var selected_id := ""
var selected_revision := ""
var compare_result: Dictionary = {}
var staged: Dictionary = {}
var receipts: Array[Dictionary] = []
var source_history: Dictionary = {}
var source_status := "not checked"
var message := "Choose a mode card to compare proposal revisions."
var last_error := ""


func setup(target: Control) -> bool:
	host = target
	var ok := refresh_sources()
	if entries.has("director-cut"):
		selected_id = "director-cut"
		selected_revision = "P01"
	_redraw()
	return ok


func _read_catalog() -> Dictionary:
	if not FileAccess.file_exists(CATALOG_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not parsed is Dictionary or parsed.get("schema", "") != "wc-proposals/1":
		return {}
	var rows: Variant = parsed.get("proposals", null)
	if not rows is Array or rows.size() != 8:
		return {}
	var out := {}
	for row in rows:
		if not row is Dictionary:
			return {}
		var id := String(row.get("id", ""))
		if id.is_empty() or out.has(id) or not row.get("revisions") is Array or row.revisions.size() < 2:
			return {}
		out[id] = row.duplicate(true)
	return out


func _digest(relative_path: String) -> String:
	var path := SOURCE_ROOT + relative_path
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var bytes := file.get_buffer(file.get_length())
	file.close()
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK or ctx.update(bytes) != OK:
		return ""
	return ctx.finish().hex_encode()


func refresh_sources() -> bool:
	var parsed := _read_catalog()
	if parsed.is_empty():
		source_status = "catalog missing or invalid"
		last_error = source_status
		_redraw()
		return false
	entries = parsed
	var all_match := true
	for id in entries:
		var entry: Dictionary = entries[id]
		var digest := _digest(String(entry.get("source", "")))
		var expected := String(entry.get("sha256", "")).to_lower()
		var history: Array = source_history.get(id, [])
		if not history.is_empty() and String(history.back().get("sha256", "")) != digest:
			history.append({"sha256": digest, "kind": "source revision changed", "observed_ms": Time.get_ticks_msec()})
		elif history.is_empty():
			history.append({"sha256": digest, "kind": "source revision observed", "observed_ms": Time.get_ticks_msec()})
		source_history[id] = history
		entry["observed_sha256"] = digest
		entry["source_verified"] = not digest.is_empty() and digest == expected
		if not entry.source_verified:
			all_match = false
	source_status = "all 8 source revisions match" if all_match else "source revision changed or unavailable"
	_redraw()
	return all_match


func proposal(id: String = "") -> Dictionary:
	var key := id if not id.is_empty() else selected_id
	return entries.get(key, {}).duplicate(true)


func select(id: String) -> bool:
	if not entries.has(id):
		last_error = "Unknown proposal ID."
		_redraw()
		return false
	selected_id = id
	selected_revision = String(entries[id].revisions[0].id)
	compare_result.clear()
	message = "Selected " + String(entries[id].title) + ". Compare its two fictional proposal revisions."
	last_error = ""
	_redraw()
	return true


func compare(left_revision: String, right_revision: String) -> Dictionary:
	var item := proposal()
	if item.is_empty():
		return _reject("No proposal selected.")
	var left := _revision(item, left_revision)
	var right := _revision(item, right_revision)
	if left.is_empty() or right.is_empty() or left_revision == right_revision:
		return _reject("Choose two different listed revisions.")
	compare_result = {
		"kind": "fictional proposal comparison",
		"proposal_id": selected_id,
		"source_title": item.title,
		"source_sha256": item.observed_sha256,
		"left": left,
		"right": right,
		"verdict": "none",
	}
	message = "Compared " + left_revision + " and " + right_revision + ". No source or release verdict is implied."
	_redraw()
	return compare_result.duplicate(true)


func stage(revision_id: String = "") -> bool:
	var item := proposal()
	if item.is_empty() or not bool(item.get("source_verified", false)):
		return _fail("Cannot stage with an unavailable or changed pinned source.")
	var rev_id := revision_id if not revision_id.is_empty() else selected_revision
	var rev := _revision(item, rev_id)
	if rev.is_empty():
		return _fail("Unknown proposal revision.")
	selected_revision = rev_id
	staged = {
		"proposal_id": selected_id,
		"title": item.title,
		"revision": rev_id,
		"label": rev.label,
		"proposal": rev.proposal,
		"source_path": item.source,
		"source_sha256": item.observed_sha256,
		"state": "staged for fictional review",
	}
	_append_receipt({
		"kind": "fictional review action",
		"action": "stage",
		"proposal_id": selected_id,
		"revision": rev_id,
		"source_sha256": item.observed_sha256,
		"result": "staged for review; no acceptance or release decision",
	})
	message = "Staged " + String(item.title) + " · " + rev_id + " for fictional review."
	last_error = ""
	_redraw()
	return true


func record_observation(data: Dictionary) -> bool:
	if staged.is_empty():
		return _fail("Stage a proposal before attaching an in-game observation.")
	if data.get("schema", "") != "wc-proposal-observation/1":
		return _fail("Observation schema is not recognized.")
	var mode := String(data.get("mode", ""))
	var frame: Variant = data.get("frame", null)
	if mode != staged.proposal_id or not frame is int or int(frame) < 0:
		return _fail("Observation must identify the staged mode and a non-negative frame.")
	var receipt := {
		"kind": "host-reported in-game state",
		"schema": "wc-proposal-observation/1",
		"proposal_id": staged.proposal_id,
		"proposal_revision": staged.revision,
		"source_sha256": staged.source_sha256,
		"mode": mode,
		"frame": int(frame),
		"scene": _safe_label(String(data.get("scene", "")), 48),
		"event": _safe_label(String(data.get("event", "")), 64),
		"capture": "none",
		"interpretation": "state report only; no gameplay outcome or product approval inferred",
	}
	_append_receipt(receipt)
	message = "Added host-reported in-game state at frame %d. No outcome was inferred." % int(frame)
	last_error = ""
	_redraw()
	return true


func handle(action: String, data: Dictionary = {}) -> bool:
	match action:
		"select": return select(String(data.get("id", "")))
		"compare": return not compare(String(data.get("left", "")), String(data.get("right", ""))).is_empty()
		"stage": return stage(String(data.get("revision", "")))
		"observe": return record_observation(data)
		"refresh": return refresh_sources()
		"clear-stage":
			staged.clear()
			message = "Staged proposal cleared. Existing receipts remain."
			_redraw()
			return true
		_: return _fail("Unsupported proposal desk action.")


func snapshot() -> Dictionary:
	return {
		"schema": "wc-proposal-desk/1",
		"source_status": source_status,
		"selected": selected_id,
		"selected_revision": selected_revision,
		"comparison": compare_result.duplicate(true),
		"staged": staged.duplicate(true),
		"source_history": source_history.duplicate(true),
		"receipts": receipts.duplicate(true),
		"last_error": last_error,
	}


func _revision(item: Dictionary, id: String) -> Dictionary:
	for row in item.get("revisions", []):
		if row is Dictionary and String(row.get("id", "")) == id:
			return row.duplicate(true)
	return {}


func _append_receipt(receipt: Dictionary) -> void:
	receipt["seq"] = receipts.size() + 1
	receipt["time_ms"] = Time.get_ticks_msec()
	receipts.append(receipt)
	if receipts.size() > 32:
		receipts.pop_front()


func _safe_label(value: String, limit: int) -> String:
	var clean := value.strip_edges()
	if clean.length() > limit:
		clean = clean.substr(0, limit)
	for c in ["\n", "\r", "\t"]:
		clean = clean.replace(c, " ")
	return clean


func _fail(text: String) -> bool:
	last_error = text
	message = text
	_redraw()
	return false


func _reject(text: String) -> Dictionary:
	_fail(text)
	return {}


func _redraw() -> void:
	if is_instance_valid(host):
		host.queue_redraw()


func paint(rect: Rect2) -> void:
	if not is_instance_valid(host):
		return
	host.draw_rect(rect, PANEL, true, -1.0, true)
	host.draw_rect(rect, Color("405c65"), false, 1.0, true)
	var left := rect.position.x + 18.0
	var width := maxf(80.0, rect.size.x - 36.0)
	var y := rect.position.y + 26.0
	_line(left, y, "PROPOSAL REVIEW DESK  /  OFFLINE", width, 16, TEAL)
	y += 24.0
	_line(left, y, source_status, width, 12, GOLD if source_status.contains("match") else RED)
	y += 23.0
	var item := proposal()
	if item.is_empty():
		_line(left, y, "No source-backed proposals loaded.", width, 13, MUTED)
		return
	_line(left, y, String(item.title) + "  ·  " + String(item.id), width, 15, INK)
	y += 20.0
	_line(left, y, "Source " + String(item.source), width, 11, MUTED)
	y += 18.0
	_line(left, y, "Revision " + String(item.observed_sha256).substr(0, 16) + "…", width, 11, TEAL)
	y += 22.0
	_line(left, y, "FICTIONAL PROPOSAL REVISIONS", width, 11, GOLD)
	y += 18.0
	for rev in item.revisions:
		_line(left, y, String(rev.id) + "  ·  " + String(rev.label), width, 12, INK)
		y += 16.0
		_line(left + 14.0, y, String(rev.proposal), width - 14.0, 11, MUTED)
		y += 26.0
	if not compare_result.is_empty():
		_line(left, y, "Comparison: " + String(compare_result.left.id) + " ↔ " + String(compare_result.right.id) + "  ·  verdict none", width, 11, TEAL)
		y += 18.0
	if not staged.is_empty():
		_line(left, y, "STAGED " + String(staged.revision) + "  ·  no acceptance", width, 12, GOLD)
		y += 17.0
	_line(left, y, "Receipts: %d  ·  %s" % [receipts.size(), message], width, 11, MUTED)
	if not receipts.is_empty():
		var latest: Dictionary = receipts.back()
		var receipt_line := "Latest: " + String(latest.kind) + " · " + String(latest.get("mode", latest.get("action", "")))
		_line(left, rect.end.y - 13.0, _fit(receipt_line, width, 10), width, 10, GOLD)


func _line(x: float, y: float, text: String, width: float, size: int, color: Color) -> void:
	if is_instance_valid(host):
		host.draw_string(ThemeDB.fallback_font, Vector2(x, y), _fit(text, width, size), HORIZONTAL_ALIGNMENT_LEFT, width, size, color)


func _fit(text: String, width: float, size: int) -> String:
	var font := ThemeDB.fallback_font
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
		return text
	var out := text
	while out.length() > 3 and font.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		out = out.substr(0, out.length() - 1)
	return out + "…"
