extends RefCounted
## Opt-in local take/question reader with an ordered-turn integrity check.

const Interview = preload("res://floor/interview.gd")
const SCHEMA := "wc-private-take/1"
const BASE := "user://local-inputs/roleplay/"

var interview = Interview.new()
var ready := false
var kind := ""
var integrity_ok := false
var status := "unavailable"
var _path := ""

func setup(path: String = "", expected_kind: String = "take") -> bool:
	ready = false
	interview = Interview.new()
	kind = ""
	integrity_ok = false
	_path = path if not path.is_empty() else BASE + ("question.json" if expected_kind == "question" else "take.json")
	if expected_kind not in ["take", "question"]:
		status = "unsupported selection kind"
		return false
	var file := FileAccess.open(_path, FileAccess.READ)
	if file == null:
		status = "reviewed local selection unavailable"
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary or parsed.get("schema", "") != SCHEMA or parsed.get("kind", "") != expected_kind:
		status = "local selection schema or kind mismatch"
		return false
	var turns: Variant = parsed.get("turns", null)
	if not turns is Array or turns.is_empty() or not parsed.has("turns_sha256"):
		status = "local selection lacks ordered turns or checksum"
		return false
	if not _roles_valid(turns, expected_kind):
		status = "local selection contains an unsupported turn"
		return false
	var digest := _checksum(turns)
	if digest != str(parsed.turns_sha256):
		status = "local selection checksum mismatch"
		return false
	if not interview.load_turns(parsed):
		status = "playback could not open local selection"
		return false
	kind = expected_kind
	ready = true
	integrity_ok = true
	status = "reviewed local selection ready"
	return true

func advance(dt: float) -> void:
	if ready: interview.advance(dt)

func handle(id: String) -> bool:
	return interview.handle(id) if ready else false

func choices() -> Array:
	return interview.choices() if ready else []

func snapshot() -> Dictionary:
	if not ready:
		return {"ready":false, "private":false, "kind":kind, "integrity_ok":integrity_ok, "status":status}
	var value: Dictionary = interview.snapshot()
	value["ready"] = true
	value["kind"] = kind
	value["integrity_ok"] = integrity_ok
	value["status"] = status
	return value

func _roles_valid(turns: Array, expected_kind: String) -> bool:
	var previous_ms := -1
	for turn in turns:
		if not turn is Dictionary or not turn.has("role") or not turn.has("text") or not turn.has("ms"):
			return false
		var role := str(turn.role)
		var text: Variant = turn.text
		if typeof(turn.ms) not in [TYPE_FLOAT, TYPE_INT] or float(turn.ms) != floor(float(turn.ms)):
			return false
		var ms := int(turn.ms)
		if role not in (["INTERVIEWER", "OMITTED"] if expected_kind == "question" else ["INTERVIEWER", "YOU", "OMITTED"]):
			return false
		if not text is String or ms < previous_ms or ms < 0:
			return false
		if role == "OMITTED" and not text.is_empty(): return false
		if role != "OMITTED" and text.is_empty(): return false
		previous_ms = ms
	return true

func _checksum(turns: Array) -> String:
	var hash := HashingContext.new()
	if hash.start(HashingContext.HASH_SHA256) != OK: return ""
	for turn in turns:
		hash.update(str(turn.role).to_utf8_buffer())
		hash.update(PackedByteArray([0]))
		hash.update(str(int(turn.ms)).to_ascii_buffer())
		hash.update(PackedByteArray([0]))
		var text_bytes := str(turn.text).to_utf8_buffer()
		if not text_bytes.is_empty(): hash.update(text_bytes)
		hash.update("\n".to_utf8_buffer())
	return hash.finish().hex_encode()
