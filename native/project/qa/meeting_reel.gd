extends SceneTree
## Silent 24-second edit of the Director's Cut rehearsal. Only the game's
## program viewport is read. No HUD, desktop, user journal or speech services.
## --fixed-fps 20 --audio-driver Dummy -s res://qa/meeting_reel.gd -- --qa --out /absolute/empty/folder
## For a headless timing and composition check, replace --out ... with --check.

const Studio = preload("res://floor/studio.gd")
const SIZE := Vector2i(1152, 720)
const FPS := 20
const DT := 1. / FPS
const QUALITY := .96
const PATTERN := "%05d.jpg"

var studio: Studio
var out := ""
var checking := false
var frame_number := 0
var shots: Array[Dictionary] = []
var failure := ""
var ink_contacts := 0
var ink_flights := 0
var ink_error := 0.
var airborne := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	checking = args.has("--check")
	var index := args.find("--out")
	var renderable := DisplayServer.get_name() != "headless" and index >= 0 and index + 1 < args.size()
	if not args.has("--qa") or (not checking and not renderable):
		print("Use -- --qa --out ABSOLUTE_EMPTY_DIRECTORY with a renderer, or -- --qa --check headlessly.")
		quit(2)
		return
	if not checking:
		out = args[index + 1]
		if not out.is_absolute_path() or DirAccess.make_dir_recursive_absolute(out) != OK \
				or not DirAccess.get_files_at(out).is_empty():
			print("Choose an empty, writable absolute directory for the numbered frames.")
			quit(2)
			return

	# Instantiate the production stage directly. The room shell would also
	# start personal settings, input and save services, which this edit omits.
	studio = Studio.new()
	root.add_child(studio)
	studio.s.setup("director-cut", 17)
	studio.build_set(args.has("--low"))
	studio.program.size = SIZE
	studio.cover_mode = 1
	await story()
	if not failure and (frame_number != FPS * 24 or studio.s.scene != "result"
			or studio.s.handover_count != 1 or studio.s.evidence.cards.get("caption_fact") != "18:40 departure"
			or ink_flights != 4 or ink_contacts < 90 or not studio.written):
		failure = "Incomplete performance"
	var result := {"schema":"wc-meeting-reel/1", "source":"Director’s Cut / fictional offline rehearsal",
		"fps":FPS, "size":[SIZE.x, SIZE.y], "count":frame_number, "seconds":frame_number * DT,
		"audio":false, "pattern":PATTERN, "first":0, "quality":QUALITY, "low_detail":studio.lite,
		"shots":shots, "handoffs":studio.s.handover_count, "live_witness_frames":studio.s.witness,
		"ink_contact_frames":ink_contacts,
		"pen_lifts":ink_flights, "peak_nib_error_mm":ink_error * 1000., "failure":failure}
	if not checking:
		var file := FileAccess.open(out.path_join("cut.json"), FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(result, "  ") + "\n")
			file.close()
		else:
			failure = "Could not write cut.json"
	print("MEETING_REEL ", "CHECK" if checking else "CAPTURE", " frames=", frame_number,
			" lifts=", ink_flights, " contact=", ink_contacts, " error=", failure)
	studio.close_set()
	studio.queue_free()
	await process_frame
	await process_frame
	quit(0 if failure.is_empty() else 1)

func story() -> void:
	# Follow the story route in meeting_lab.gd. Omit the opening turns from
	# the edit, then film 42 successive pictures of Eagle surviving the cut.
	for action in ["agree", "request", "switch-board", "inspect-log", "mail-question", "continue", "continue"]:
		cue(action)
	settle()
	for i in 5:
		pose()
		if not checking:
			await RenderingServer.frame_post_draw
	cue("close-a")
	await shot("On air", 42)
	cue("confirm")
	cue("show-screen")
	await shot("Eagle on the deck", 36, 6)
	cue("hand-over")
	await shot("Lion passes the deck", 48)
	cue("wave")
	if not failure and (studio.s.owner != 1 or studio.deck.get_instance_id() != studio.original_deck_id):
		failure = "The receiver lost the shared device"
	await shot("Eagle receives", 26, 3)
	for action in ["show-card-a", "compare", "quiet", "show-page"]:
		cue(action)
	await shot("Ferry 7 departure", 40, 7)
	for action in ["read-depart", "caption-depart", "continue", "write"]:
		cue(action)
	await shot("Ganesha takes the minutes", 30)
	await shot("Drawing the handoff", 89)
	cue("show-screen")
	await shot("The finished note", 36, 6)
	cue("beads")
	await shot("Quiet moment", 35)
	await shot("Japa", 64)
	cue("bow")
	await shot("Closing bow", 34)
	settle()

func settle() -> void:
	for i in 7 * FPS:
		if not studio.s.blocked() or failure:
			return
		studio.s.advance(DT)
	failure = "Story stalled at " + studio.s.scene

func cue(action: String) -> void:
	settle()
	if not failure and not studio.s.handle(action, "qa"):
		failure = "Rejected %s in %s" % [action, studio.s.scene]

func pose() -> void:
	studio.update_set(DT)
	if checking:
		# The headless stage never observes presented pixels. Use the actual
		# synthetic feed counters only in this non-recording timing check.
		studio.s.observe(studio.feeds[0].sequence - 1, studio.feeds[1].sequence - 1)

func shot(title: String, count: int, trim: int = 0) -> void:
	if failure:
		return
	for skip in trim:
		studio.s.advance(DT)
	var row := {"title":title, "first":frame_number, "scene":studio.s.scene, "action":studio.s.act,
		"cast":studio.s.cast.slice(0, 2), "owner":studio.s.owner, "seconds":count * DT}
	for k in count:
		pose()
		compose(title, smoothstep(0., float(count - 1), k))
		validate(title)
		if failure:
			return
		if not checking:
			# Let dependent live textures resolve after each cut. The scene
			# clock stays at this exact frame while the GPU catches up.
			if k == 0:
				for warm in 2:
					await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var image := studio.program.get_texture().get_image()
			if not image or image.get_size() != SIZE or not has_picture(image):
				failure = "Missing program picture at frame %d" % frame_number
				return
			if image.save_jpg(out.path_join(PATTERN % frame_number), QUALITY) != OK:
				failure = "Frame %d could not be saved" % frame_number
				return
		frame_number += 1
		studio.s.advance(DT)
	row["count"] = frame_number - int(row.first)
	shots.append(row)
	print("SHOT ", row.first, " +", row.count, " ", title)

func has_picture(image: Image) -> bool:
	# Fail on a blank render target instead of exporting a black reel.
	var first := image.get_pixel(0, 0)
	for y in range(30, SIZE.y, 60):
		for x in range(32, SIZE.x, 64):
			if image.get_pixel(x, y) != first:
				return true
	return false

func compose(title: String, u: float) -> void:
	var deck := studio.deck
	var center := deck.global_position
	var axis := deck.global_basis.z.normalized()
	var eye := Vector3.ZERO
	var angle := 32.
	match title:
		"On air", "Closing bow":
			var move := 1. - u if title == "Closing bow" else u
			center = Vector3(-.12, 1.65, .58)
			angle = 33.5
			eye = Vector3(0, 1.96, lerpf(5.45, 5.10, move))
		"Eagle on the deck", "The finished note":
			center = deck.screen_point(Vector2(.5, .5))
			var distance := 1.61 if title == "Eagle on the deck" else 1.36
			if title == "Eagle on the deck":
				center -= deck.global_basis.y * .072
			eye = center + axis * distance + Vector3(lerpf(.13, -.04, u), .03, 0.)
			angle = 34.5 if title == "Eagle on the deck" else 33.
		"Lion passes the deck":
			center = Vector3(deck.global_position.x * .11, 1.60, .72)
			eye = Vector3(lerpf(-.24, .24, u), 1.92, 4.85)
			angle = 33.5
		"Eagle receives":
			center = Vector3(1.16, 1.73, .77)
			eye = Vector3(lerpf(.65, .9, u), 1.95, 3.86)
			angle = 35.
		"Ferry 7 departure":
			eye = center + axis * lerpf(1.36, 1.23, u) + Vector3(-.07, .01, 0.)
		"Ganesha takes the minutes":
			center = Vector3(-1.15, 1.73, 1.08)
			eye = Vector3(lerpf(-1.32, -1.14, u), 3.00, 3.61)
			angle = 40.
		"Drawing the handoff":
			center = deck.screen_point(Vector2(.5, .47))
			eye = center + axis * 1.48 + Vector3(lerpf(.17, -.08, u), 0., .12)
			angle = lerpf(32., 29.5, u)
		"Quiet moment":
			center = Vector3(-1.11, 1.66, 1.05)
			eye = Vector3(lerpf(-.79, -1., u), 2.08, 4.03)
			angle = 35.
		"Japa":
			center = studio.ensemble._bead_center(0) + Vector3(0., -.12, .14)
			eye = center + Vector3(lerpf(.16, .03, u), .10, 1.17)
			angle = lerpf(30., 28., u)
		_:
			failure = "Unknown camera"
			return
	studio.lens.position = eye
	studio.lens.look_at(center, deck.global_basis.y if title == "Drawing the handoff" else Vector3.UP)
	studio.lens.fov = angle

func in_view(point: Vector3) -> bool:
	var uv := studio.lens.unproject_position(point) / Vector2(SIZE)
	return not studio.lens.is_position_behind(point) and Rect2(.015, .015, .97, .97).has_point(uv)

func validate(title: String) -> void:
	if studio.s.mode != "director-cut" or studio.browser.pixels or studio.projection_desk or studio.mail_face:
		failure = "Unexpected source"
		return
	match title:
		"Eagle on the deck", "The finished note", "Drawing the handoff", "Lion passes the deck":
			var texture := studio.deck.screen_material.albedo_texture
			if title in ["Eagle on the deck", "Lion passes the deck"] and texture != studio.call_vp.get_texture():
				failure = "Lost live return"
			if title in ["Drawing the handoff", "The finished note"] and texture != studio.scribe.viewport.get_texture():
				failure = "Lost tablet drawing"
			for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
				if not in_view(studio.deck.screen_point(uv)):
					failure = "Screen cropped during " + title
					return
		"Ferry 7 departure":
			if studio.cards.active_card != "B":
				failure = "Missing labeled card"
			for x in [-.41, .41]:
				for y in [-.255, .255]:
					if not in_view(studio.cards.to_global(Vector3(x, y, .032))):
						failure = "Printed ticket cropped"
		"Japa":
			for bead in studio.ensemble._mala:
				if not bead.visible or not in_view(bead.global_position):
					failure = "Missing bead in close-up"
					return
	if title in ["Ganesha takes the minutes", "Drawing the handoff"]:
		var pen := studio.scribe
		if studio.ensemble.speaker != 0 or not pen.stylus.visible or not in_view(pen.tip_point) or pen.tip_error > .001:
			failure = "Lost the pen at frame %d" % frame_number
		ink_error = maxf(ink_error, pen.tip_error)
		if pen.contact:
			ink_contacts += 1
		elif not airborne:
			ink_flights += 1
		airborne = not pen.contact
