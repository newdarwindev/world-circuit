extends SceneTree

const Cards = preload("res://floor/line_cards.gd")
const Catalog = preload("res://app/catalog.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run()

func check(name: String, passed: bool) -> void:
	if not passed: failures.append(name)
	print(("PASS " if passed else "FAIL ") + name)

func joined(values: Array[String]) -> String:
	var out := ""
	for value in values: out += value
	return out

func _run() -> void:
	var font: Font = Catalog.font_file(false)
	var short := "Exact synthetic alternative."
	var pane = Cards.new()
	check("short option opens in one page", pane.setup([["exact-4", short]], 960.0, 680.0, font) and pane.page_count == 1)
	check("short option returns exact selected id", pane.activate("line-select") == "exact-4")
	check("exit returns to cue choice", pane.activate("take-choose") == "take-choose")
	check("invalid alternatives leave pane empty", not pane.setup([["bad-id", short]], 960.0, 680.0, font) and pane.page_count == 0)
	var long_line := "Exact synthetic wording remains in source order. ".repeat(160)
	check("small width pages a long line", pane.setup([["exact-7", long_line], ["exact-9", "Another full synthetic alternative."]], 320.0, 480.0, font) and pane.page_count > 1)
	var small_pages: Array[String] = pane.pages.duplicate()
	check("small pages preserve every character", joined(small_pages) == long_line)
	var small_count: int = pane.page_count
	check("keyboard style option navigation updates exact choice", pane.activate("line-option-next").is_empty() and pane.activate("line-select") == "exact-9")
	check("option change resets paging", pane.page == 0)
	check("large width paginates without clipping", pane.setup([["exact-7", long_line]], 1280.0, 800.0, font) and pane.page_count >= 1 and joined(pane.pages) == long_line)
	check("large width needs no more pages than small", pane.page_count <= small_count)
	check("small panel retains long-option measurements", pane.setup([["exact-7", long_line], ["exact-9", "Another exact synthetic line."]], 320.0, 480.0, font) and pane.page_count > 1)
	var small_rect := Rect2(0, 0, 320, 480)
	var small_controls: Array[Dictionary] = pane.control_layout(small_rect)
	check("small touch layout exposes every action", small_controls.size() >= 7)
	check("small touch targets stay inside pane and exceed minimum height", _targets_fit(small_controls, small_rect))
	var large_rect := Rect2(0, 0, 1280, 800)
	var large_controls: Array[Dictionary] = pane.control_layout(large_rect)
	check("large layout exposes line and page actions", large_controls.size() >= 5)
	check("large targets stay inside pane and exceed minimum height", _targets_fit(large_controls, large_rect))
	if failures.is_empty():
		print("LINE_CARDS_QA_OK")
		quit(0)
	else:
		print("LINE_CARDS_QA_FAILED " + JSON.stringify(failures))
		quit(1)

func _targets_fit(controls: Array[Dictionary], rect: Rect2) -> bool:
	for item in controls:
		var target: Rect2 = item.rect
		if target.size.y < 48.0 or not rect.encloses(target): return false
	return true
