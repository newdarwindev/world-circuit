extends SceneTree
## Headless contract checks for proposal source revisions and in-game receipts.

const Desk := preload("res://partners/proposal_desk.gd")
const Catalog := preload("res://app/catalog.gd")
var failures: Array[String] = []
var checks: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(label: String, ok: bool) -> void:
	checks.append(label)
	if not ok: failures.append(label)

func _run() -> void:
	var surface := Control.new()
	root.add_child(surface)
	var desk := Desk.new()
	check("catalog_sources_match_pinned_public_files", desk.setup(surface))
	check("eight_published_mode_titles_loaded", desk.entries.size() == Catalog.MODES.size())
	for index in Catalog.MODES.size():
		var mode: String = Catalog.MODES[index]
		check("title_matches_" + mode, desk.entries.has(mode) and desk.entries[mode].title == Catalog.TITLES[index])

	check("select_director_cut", desk.select("director-cut"))
	var compared: Dictionary = desk.compare("P01", "P02")
	check("comparison_keeps_fictional_label_and_no_verdict", compared.get("kind", "") == "fictional proposal comparison" and compared.get("verdict", "missing") == "none")
	check("same_revision_comparison_rejected", desk.compare("P01", "P01").is_empty())
	check("proposal_stages_without_acceptance", desk.stage("P02") and desk.staged.get("state", "") == "staged for fictional review")
	check("stage_receipt_identifies_fictional_action", desk.receipts.size() == 1 and desk.receipts[0].kind == "fictional review action")

	var observed := {
		"schema": "wc-proposal-observation/1",
		"mode": "director-cut",
		"frame": 48,
		"scene": "cut-two",
		"event": "stage-hold",
	}
	check("host_reported_observation_attaches", desk.record_observation(observed))
	var observation: Dictionary = desk.receipts.back()
	check("observation_is_separate_and_no_capture_claim", observation.kind == "host-reported in-game state" and observation.capture == "none" and observation.interpretation.contains("no gameplay outcome"))
	check("wrong_mode_observation_rejected", not desk.record_observation({"schema":"wc-proposal-observation/1","mode":"zoo-shift","frame":1}))
	check("negative_frame_rejected", not desk.record_observation({"schema":"wc-proposal-observation/1","mode":"director-cut","frame":-1}))
	var before_clear := desk.receipts.size()
	check("clear_stage_keeps_receipts", desk.handle("clear-stage") and desk.staged.is_empty() and desk.receipts.size() == before_clear)

	print(JSON.stringify({
		"schema": "wc-proposal-desk-qa/1",
		"status": "PASS" if failures.is_empty() else "FAIL",
		"headless": DisplayServer.get_name() == "headless",
		"source_status": desk.source_status,
		"checks": checks,
		"failures": failures,
		"receipt_kinds": desk.receipts.map(func(row): return row.get("kind", "")),
		"release_or_approval_claimed": false,
	}))
	surface.queue_free()
	quit(0 if failures.is_empty() else 1)
