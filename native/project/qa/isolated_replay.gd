extends SceneTree
## Re-run the public comparison/shift suites and replay five exact relay packets.
const Relay = preload("res://floor/public_relay.gd")
const EXPECTED := [
	{"serial":1,"events":1,"end_tick":133,"scene":"reveal","owner":0,"points":0,"transfers":0},
	{"serial":2,"events":2,"end_tick":242,"scene":"conceal","owner":0,"points":0,"transfers":0},
	{"serial":3,"events":3,"end_tick":328,"scene":"answer","owner":1,"points":0,"transfers":1},
	{"serial":4,"events":6,"end_tick":456,"scene":"answer","owner":1,"points":125,"transfers":1},
	{"serial":5,"events":6,"end_tick":639,"scene":"reveal","owner":0,"points":125,"transfers":1}
]

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check_case(name: String, okay: bool) -> void:
	if not okay:
		failures.append(name)

func run_existing_case(script_name: String, prefix: String, expected: int) -> int:
	var output: Array = []
	var project_root := ProjectSettings.globalize_path("res://")
	var script_path := "res://qa/" + script_name
	var code := OS.execute(OS.get_executable_path(), [
		"--headless", "--audio-driver", "Dummy", "--single-threaded-scene",
		"--path", project_root, "-s", script_path
	], output, true)
	var combined := "\n".join(PackedStringArray(output))
	var passed := 0
	var seen := 0
	for line in combined.split("\n"):
		if line.begins_with(prefix):
			seen += 1
			if line.ends_with("=true"):
				passed += 1
	check_case(script_name + "_exit", code == 0 and not "ERROR:" in combined)
	check_case(script_name + "_check_count", seen == expected and passed == expected)
	return passed

func run_packets() -> void:
	var relay := Relay.new()
	relay.setup(true)
	for expected in EXPECTED:
		var filename := "take-%02d.json" % int(expected.serial)
		var path := ProjectSettings.globalize_path("res://../evidence/" + filename)
		var decoder := JSON.new()
		var parsed := decoder.parse(FileAccess.get_file_as_string(path))
		check_case("packet_%d_json" % expected.serial, parsed == OK and decoder.data is Dictionary)
		if parsed != OK or not decoder.data is Dictionary:
			continue
		var packet: Dictionary = decoder.data
		var result: Dictionary = relay.receive(packet)
		check_case("packet_%d_accepted" % expected.serial, bool(result.get("accepted", false)))
		if not bool(result.get("accepted", false)):
			continue
		var shadow = result.get("shadow")
		var state: Dictionary = result.get("state", {})
		check_case("packet_%d_serial" % expected.serial, int(result.get("serial", -1)) == int(expected.serial))
		check_case("packet_%d_count" % expected.serial, int(result.get("event_count", -1)) == int(expected.events))
		check_case("packet_%d_scene" % expected.serial, shadow != null and String(shadow.scene) == String(expected.scene) and String(state.get("scene", "")) == String(expected.scene))
		check_case("packet_%d_tick" % expected.serial, shadow != null and int(state.get("instant_frame", -1)) == int(expected.end_tick))
		check_case("packet_%d_owner" % expected.serial, shadow != null and int(shadow.owner) == int(expected.owner))
		check_case("packet_%d_points" % expected.serial, shadow != null and int(shadow.score) == int(expected.points))
		check_case("packet_%d_transfer" % expected.serial, shadow != null and int(shadow.handover_count) == int(expected.transfers))

func run() -> void:
	var duel := run_existing_case("duel_comparison.gd", "DUEL_COMPARE ", 29)
	var shift := run_existing_case("shift_case.gd", "SHIFT_CASE ", 32)
	run_packets()
	var packet_checks := 0
	for label in failures:
		if label.begins_with("packet_"):
			packet_checks += 1
	var result := {
		"status": "PASS" if failures.is_empty() and duel == 29 and shift == 32 else "FAIL",
		"duelChecks": duel,
		"shiftChecks": shift,
		"packetsAccepted": 5 if packet_checks == 0 else 0,
		"packetsMatched": 5 if packet_checks == 0 else 0,
	}
	print("ISOLATED_RESULT ", JSON.stringify(result))
	quit(0 if result.status == "PASS" else 1)
