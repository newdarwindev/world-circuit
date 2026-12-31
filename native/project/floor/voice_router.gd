extends RefCounted
## Bounded command and role resolver. ASR and UI feed this class exact text or
## the action/target pair already returned by the voice intent adapter.

const MAX_INPUT_CHARS := 120
const FOCUS_MAX_AGE_MS := 4000
const CATEGORY_MAX_AGE_MS := 6000
const CONFIRM_MAX_AGE_MS := 6000

const CATEGORIES := ["show", "close", "switch", "gesture", "apply", "discard", "restore", "cue", "transport", "count"]
const SCORED_ACTIONS := ["apply", "discard", "restore", "hand-over"]
const ANIMALS := ["lion", "tiger", "bear", "panda", "otter", "wolf", "fox", "cat", "leopard", "bat", "frog", "beetle", "eagle", "owl", "ganesha"]
const SCREEN_NAMES := ["screen-a", "screen-b", "feed-a", "feed-b", "left-screen", "right-screen"]
const STATIONS := ["deck", "mail", "paper", "screen", "board", "feed-a", "feed-b", "screen-a", "screen-b", "left-screen", "right-screen", "lion", "tiger", "bear", "panda", "otter", "wolf", "fox", "cat", "leopard", "bat", "frog", "beetle", "eagle", "owl", "ganesha"]
const CATEGORY_TARGETS := {
	"show": ["deck", "mail", "paper", "screen", "board", "left-screen", "right-screen", "screen-a", "screen-b", "feed-a", "feed-b", "lion", "tiger", "bear", "panda", "otter", "wolf", "fox", "cat", "leopard", "bat", "frog", "beetle", "eagle", "owl", "ganesha"],
	"close": ["feed-a", "feed-b", "screen-a", "screen-b", "left-screen", "right-screen"],
	"switch": ["board"],
	"gesture": ["wave", "bow"],
	"apply": ["amber"],
	"discard": ["draft"],
	"restore": ["blue"],
	"cue": ["next"],
	"transport": ["pause", "resume", "stop"],
	"count": ["beads"],
}

var _phrases: Dictionary = {}
var _category := ""
var _category_at := -1
var _mode := "focused"
var _mode_seat := -1
var _focus_seat := -1
var _focus_station := ""
var _focus_scored := false
var _focus_revision := 0
var _focus_at := -1
var _seat_stations: Dictionary = {}
var _seat_scored: Dictionary = {}
var _named_targets: Dictionary = {}
var _pending_route: Dictionary = {}
var _next_ticket := 1
var _pending: Dictionary = {}


func _init() -> void:
	_add("meeting", "", ["start meeting", "begin meeting"])
	_add("show", "deck", ["show deck", "open deck", "display deck"])
	_add("show", "mail", ["show mail", "open mail", "display mail"])
	_add("close", "feed-a", ["close feed a", "close screen a"])
	_add("close", "feed-b", ["close feed b", "close screen b"])
	_add("switch", "board", ["switch board", "show board", "open board"])
	_add("hand-over", "deck", ["pass the deck", "hand over the deck"])
	_add("gesture", "wave", ["wave", "make a wave"])
	_add("gesture", "bow", ["bow", "make a bow"])
	_add("apply", "amber", ["apply amber", "choose amber"])
	_add("discard", "draft", ["discard draft", "remove draft"])
	_add("restore", "blue", ["restore blue", "choose blue"])
	_add("cue", "next", ["next cue", "advance cue"])
	_add("transport", "pause", ["pause", "pause rehearsal"])
	_add("transport", "resume", ["resume", "continue rehearsal"])
	_add("transport", "stop", ["stop rehearsal", "end rehearsal"])
	_add("show", "paper", ["show paper", "open paper"])
	_add("write", "note", ["write a note", "make a note"])
	_add("show", "screen", ["show screen", "open screen"])
	_add("count", "beads", ["count beads", "show bead count"])
	for category in CATEGORIES:
		_add("category", category, [category])
	for target in STATIONS + ["wave", "bow", "amber", "blue", "beads", "pause", "resume", "stop", "next", "draft"]:
		_add("target", target, ["target " + target.replace("-", " ")])
	for action in CATEGORIES:
		for target in CATEGORY_TARGETS[action]:
			_add(action, target, [action + " " + target.replace("-", " "), action + " the " + target.replace("-", " ")])


func set_focus(seat: int, station: String, scored: bool, now_ms: int = -1, revision: int = -1) -> Dictionary:
	if seat < 0 or seat > 1 or not _valid_station(station):
		_clear_turn()
		_focus_at = -1
		return _reject("invalid-focus")
	var now := _clock(now_ms)
	var changed := seat != _focus_seat or station != _focus_station or scored != _focus_scored
	# A host may reuse its revision across a handoff. Only uninterrupted
	# refreshes of the same context may keep an unfinished cue alive.
	if changed or (revision >= 0 and revision != _focus_revision) or not _focus_is_fresh(now):
		_clear_turn()
	_focus_seat = seat
	_focus_station = station
	_focus_scored = scored
	_seat_scored[seat] = scored
	if revision >= 0:
		_focus_revision = revision
	elif changed:
		_focus_revision += 1
	_focus_at = now
	return {"ok": true, "revision": _focus_revision}


func set_mode(mode: String, seat: int = -1) -> Dictionary:
	if mode not in ["focused", "named", "seat"]:
		return _reject("invalid-routing-mode")
	if mode == "seat" and (seat < 0 or seat > 1 or not _seat_stations.has(seat)):
		return _reject("seat-station-not-bound")
	_mode = mode
	_mode_seat = seat if mode == "seat" else -1
	_clear_turn()
	return {"ok": true, "mode": _mode, "seat": _mode_seat}


func bind_seat_station(seat: int, station: String) -> Dictionary:
	if seat < 0 or seat > 1 or not _valid_station(station):
		return _reject("invalid-seat-binding")
	_seat_stations[seat] = station
	_clear_turn()
	return {"ok": true, "seat": seat, "station": station}


func bind_named_target(name: String, seat: int, station: String) -> Dictionary:
	if name.length() > 64 or station.length() > 32:
		return _reject("unsafe-named-binding")
	var key := _target_key(name)
	if key not in STATIONS or seat < 0 or seat > 1 or not _valid_station(station):
		return _reject("invalid-named-binding")
	_named_targets[key] = {"seat": seat, "station": station, "scored": bool(_seat_scored.get(seat, false))}
	_clear_turn()
	return {"ok": true, "name": key, "seat": seat, "station": station}


func set_seat_scored(seat: int, scored: bool) -> Dictionary:
	if seat < 0 or seat > 1:
		return _reject("invalid-seat")
	_seat_scored[seat] = scored
	if _focus_seat == seat:
		_focus_scored = scored
	_clear_turn()
	return {"ok": true, "seat": seat, "scored": scored}


func switch_category(category: String, now_ms: int = -1) -> Dictionary:
	_clear_turn()
	if category.length() > 32:
		return _reject("unsafe-category")
	var key := _normalize(category)
	if key not in CATEGORIES:
		return _reject("unknown-category")
	var now := _clock(now_ms)
	if not _focus_is_fresh(now):
		return _reject("stale-focus")
	_category = key
	_category_at = now
	return {"ok": true, "status": "need-target", "category": _category, "targets": _category_options(_category)}


func _clear_turn() -> void:
	_pending.clear()
	clear_category()


func clear_category() -> void:
	_category = ""
	_category_at = -1
	_pending_route.clear()


func clear_pending_route() -> void:
	_pending_route.clear()


func resolve_phrase(text: String, source: String = "typed", now_ms: int = -1) -> Dictionary:
	_pending.clear()
	if source not in ["typed", "palette", "recognizer"]:
		_pending_route.clear()
		return _reject("invalid-source")
	if text.length() > MAX_INPUT_CHARS or text.contains("\n") or text.contains("\r"):
		_pending_route.clear()
		return _reject("unsafe-input")
	var phrase := _normalize(text)
	if phrase.is_empty():
		_pending_route.clear()
		return _reject("empty-input")
	var now := _clock(now_ms)
	if not _pending_route.is_empty():
		if not _pending_route_is_fresh(now):
			_pending_route.clear()
			return _reject("station-selection-expired")
		var route_phrase := phrase.trim_prefix("target ")
		var route_name := _target_key(route_phrase)
		if _named_targets.has(route_name):
			return _resolve_pending_route(route_name, now)
		if not _phrases.has(phrase):
			_pending_route.clear()
			return _reject("unknown-named-target")
		_pending_route.clear()
	if _category_active(now):
		if phrase in CATEGORIES:
			return switch_category(phrase, now)
		var target := _target_key(phrase.trim_prefix("target "))
		if target in CATEGORY_TARGETS[_category]:
			return _route(_category, target, now)
		# An explicit target must never be reinterpreted as a new action.
		if phrase.begins_with("target ") or not _phrases.has(phrase):
			return _reject("target-not-in-category")
		# Complete allowlisted commands can replace an unfinished category turn.
	var intent: Dictionary = _phrases.get(phrase, {})
	if intent.is_empty():
		clear_category()
		return _reject("unknown-or-ambiguous-phrase")
	if intent.action == "category":
		return switch_category(intent.target, now)
	if intent.action == "target":
		return _reject("target-without-category")
	return _route(intent.action, intent.target, now)


func resolve_intent(action: String, target: String, source: String = "recognizer", now_ms: int = -1) -> Dictionary:
	_pending.clear()
	if source not in ["typed", "palette", "recognizer"]:
		_pending_route.clear()
		return _reject("invalid-source")
	if action.length() > 48 or target.length() > 64 or action.contains("\n") or target.contains("\n") or action.contains("\r") or target.contains("\r"):
		_pending_route.clear()
		return _reject("unsafe-input")
	var safe_action := _normalize(action).replace(" ", "-")
	var safe_target := _target_key(target)
	var now := _clock(now_ms)
	if safe_action == "category":
		return switch_category(safe_target, now)
	if safe_action == "target":
		if not _pending_route.is_empty():
			return _resolve_pending_route(safe_target, now)
		if not _category_active(now):
			return _reject("target-without-category")
		if safe_target not in CATEGORY_TARGETS[_category]:
			return _reject("target-not-in-category")
		return _route(_category, safe_target, now)
	_pending_route.clear()
	if not _allowed_pair(safe_action, safe_target):
		return _reject("unsupported-action-target")
	return _route(safe_action, safe_target, now)


func confirm(ticket: String, yes: bool, now_ms: int = -1) -> Dictionary:
	var now := _clock(now_ms)
	if _pending.is_empty() or ticket != str(_pending.get("ticket", "")):
		return _reject("unknown-confirmation")
	var pending := _pending.duplicate(true)
	_pending.clear()
	if not _within_window(now, pending.expires_at, CONFIRM_MAX_AGE_MS):
		return _reject("confirmation-expired")
	if _focus_revision != int(pending.focus_revision) or not _focus_is_fresh(now):
		return _reject("confirmation-context-stale")
	if str(pending.mode) != _mode or int(pending.mode_seat) != _mode_seat:
		return _reject("confirmation-routing-changed")
	if not yes:
		return {"ok": true, "status": "cancelled"}
	return _dispatch_result(pending.action, pending.target, pending.seat, pending.station, true)


func snapshot() -> Dictionary:
	return {"mode": _mode, "mode_seat": _mode_seat, "focus_seat": _focus_seat,
		"focus_station": _focus_station, "focus_revision": _focus_revision,
		"category": _category, "pending": _pending.duplicate(true),
		"pending_route": _pending_route.duplicate(true)}


func _route(action: String, target: String, now: int) -> Dictionary:
	if not _focus_is_fresh(now):
		clear_category()
		return _reject("stale-focus")
	# Keep the displayed category usable after an unavailable or wrong-seat
	# selection. Consume it only when advancing to the next prompt or dispatch.
	var needs_binding := target in ANIMALS or target in SCREEN_NAMES
	if _mode == "named":
		if _named_targets.has(target):
			return _route_to_name(action, target, target, now)
		if needs_binding:
			return _reject("unbound-named-target")
		var choices := _named_choices(-1)
		if choices.is_empty():
			return _reject("named-target-required")
		clear_category()
		_pending_route = {"action": action, "command_target": target,
			"focus_revision": _focus_revision, "mode": _mode, "mode_seat": _mode_seat,
			"expires_at": now + CATEGORY_MAX_AGE_MS}
		return {"ok": true, "status": "need-station", "action": action,
			"target": target, "targets": choices, "expires_at": now + CATEGORY_MAX_AGE_MS}

	var seat := _focus_seat
	var station := _focus_station
	var route_scored := _focus_scored
	if _mode == "seat":
		seat = _mode_seat
		station = str(_seat_stations.get(seat, ""))
		route_scored = bool(_seat_scored.get(seat, false))
		if station.is_empty():
			return _reject("seat-station-not-bound")
	if needs_binding:
		if _mode == "focused" and action == "show":
			return _reject("named-target-requires-named-mode")
		if not _named_targets.has(target):
			return _reject("unbound-named-target")
		if int(_named_targets[target].seat) != seat:
			return _reject("target-belongs-to-other-seat")
		station = str(_named_targets[target].station)
	if not _valid_station(station):
		return _reject("invalid-resolved-station")
	return _dispatch_or_confirm(action, target, seat, station, route_scored, now)


func _resolve_pending_route(name: String, now: int) -> Dictionary:
	if not _pending_route_is_fresh(now):
		_pending_route.clear()
		return _reject("station-selection-expired")
	if not _named_targets.has(name):
		_pending_route.clear()
		return _reject("unknown-named-target")
	var pending_route := _pending_route.duplicate(true)
	_pending_route.clear()
	if int(pending_route.focus_revision) != _focus_revision or str(pending_route.mode) != _mode or int(pending_route.mode_seat) != _mode_seat:
		return _reject("station-selection-context-stale")
	return _route_to_name(str(pending_route.action), str(pending_route.command_target), name, now)


func _route_to_name(action: String, target: String, name: String, now: int) -> Dictionary:
	if not _named_targets.has(name):
		return _reject("unknown-named-target")
	var binding: Dictionary = _named_targets[name]
	var seat := int(binding.seat)
	var station := str(binding.station)
	if not _valid_station(station):
		return _reject("invalid-resolved-station")
	var scored := bool(_seat_scored.get(seat, binding.get("scored", false)))
	return _dispatch_or_confirm(action, target, seat, station, scored, now)


func _dispatch_or_confirm(action: String, target: String, seat: int, station: String, scored: bool, now: int) -> Dictionary:
	clear_category()
	if scored and action in SCORED_ACTIONS:
		var ticket := "vr-%d-%d" % [_next_ticket, _focus_revision]
		_next_ticket += 1
		_pending = {"ticket": ticket, "action": action, "target": target, "seat": seat,
			"station": station, "focus_revision": _focus_revision, "mode": _mode,
			"mode_seat": _mode_seat, "expires_at": now + CONFIRM_MAX_AGE_MS}
		return {"ok": true, "status": "confirm", "ticket": ticket, "action": action,
			"target": target, "seat": seat, "station": station, "expires_at": now + CONFIRM_MAX_AGE_MS}
	return _dispatch_result(action, target, seat, station, false)


func _pending_route_is_fresh(now: int) -> bool:
	return not _pending_route.is_empty() and _focus_is_fresh(now) and \
		_focus_revision == int(_pending_route.focus_revision) and \
		_within_window(now, _pending_route.expires_at, CATEGORY_MAX_AGE_MS)


func _within_window(now: int, expires_at: int, duration: int) -> bool:
	return now >= expires_at - duration and now <= expires_at


func _category_options(category: String) -> Array:
	var out: Array = []
	for target in CATEGORY_TARGETS.get(category, []):
		var target_name: String = str(target)
		var needs_binding: bool = target_name in ANIMALS or target_name in SCREEN_NAMES
		if needs_binding and not _named_targets.has(target):
			continue
		if _mode == "focused" and category == "show" and needs_binding:
			continue
		if _mode == "focused" and category == "close" and needs_binding and int(_named_targets[target].seat) != _focus_seat:
			continue
		if _mode == "seat" and needs_binding and int(_named_targets[target].seat) != _mode_seat:
			continue
		out.append(target_name)
	return out


func _named_choices(seat: int) -> Array:
	var out: Array = []
	for name in _named_targets:
		if seat < 0 or int(_named_targets[name].seat) == seat:
			out.append(name)
	out.sort()
	return out


func _dispatch_result(action: String, target: String, seat: int, station: String, confirmed: bool) -> Dictionary:
	return {"ok": true, "status": "dispatch", "action": action, "target": target,
		"seat": seat, "station": station, "confirmed": confirmed}


func _focus_is_fresh(now: int) -> bool:
	return _focus_seat >= 0 and _focus_at >= 0 and now >= _focus_at and now - _focus_at <= FOCUS_MAX_AGE_MS


func _category_active(now: int) -> bool:
	if _category.is_empty():
		return false
	if now < _category_at or now - _category_at > CATEGORY_MAX_AGE_MS:
		clear_category()
		return false
	return true


func _allowed_pair(action: String, target: String) -> bool:
	if action == "meeting": return target.is_empty()
	if action == "hand-over": return target == "deck"
	if action == "write": return target == "note"
	if action == "show": return target in CATEGORY_TARGETS.show
	return CATEGORY_TARGETS.has(action) and target in CATEGORY_TARGETS[action]


func _valid_station(station: String) -> bool:
	return station in STATIONS


func _add(action: String, target: String, forms: Array) -> void:
	for form in forms:
		_phrases[_normalize(str(form))] = {"action": action, "target": target}


func _target_key(text: String) -> String:
	return _normalize(text).replace(" ", "-")


func _normalize(text: String) -> String:
	var regex := RegEx.new()
	regex.compile("[^a-z0-9]+")
	return " ".join(regex.sub(text.to_lower(), " ", true).strip_edges().split(" ", false))


func _clock(supplied: int) -> int:
	return Time.get_ticks_msec() if supplied < 0 else supplied


func _reject(reason: String) -> Dictionary:
	return {"ok": false, "status": "rejected", "reason": reason}
