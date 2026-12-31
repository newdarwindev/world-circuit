extends RefCounted
## Parser for the local Stean workshop launch contract.
## It returns data only; callers must still route through the existing seat API.

const ENTRIES := ["catalog", "workspace", "task"]
const FIXTURES := {
	"shift": {
		"id": "world-circuit/play-shift",
		"command": "play-shift",
	},
	"studio": {
		"id": "world-circuit/free-studio",
		"command": "free-studio",
	},
}

static func parse(args: PackedStringArray) -> Dictionary:
	var has_stean := args.has("--stean")
	var entry := "catalog"
	var fixture := ""
	var seen := {}
	var i := 0
	while i < args.size():
		var arg := args[i]
		if arg == "--stean":
			if seen.has(arg):
				return _reject("duplicate --stean")
			seen[arg] = true
			i += 1
			continue
		if arg in ["--stean-entry", "--stean-fixture"]:
			if seen.has(arg) or i + 1 >= args.size():
				return _reject("missing or duplicate " + arg)
			seen[arg] = true
			var value := args[i + 1]
			if arg == "--stean-entry":
				if value not in ENTRIES:
					return _reject("unsupported Stean entry")
				entry = value
			else:
				if not FIXTURES.has(value):
					return _reject("unsupported Stean fixture")
				fixture = value
			i += 2
			continue
		if arg.begins_with("--stean-"):
			return _reject("unsupported Stean argument")
		i += 1

	if seen.has("--stean-entry") != has_stean or seen.has("--stean-fixture") != has_stean:
		return _reject("entry and fixture require --stean and each other")
	if not has_stean:
		return {"accepted": true, "requested": false}
	if fixture.is_empty():
		return _reject("a named fixture is required for workshop launch")
	return {
		"accepted": true,
		"requested": true,
		"entry": entry,
		"fixture": fixture,
		"fixture_id": FIXTURES[fixture]["id"],
		"command_id": FIXTURES[fixture]["command"],
	}

static func _reject(reason: String) -> Dictionary:
	return {"accepted": false, "reason": reason}
